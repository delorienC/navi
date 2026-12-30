package io.github.delorienc.navi

import android.Manifest
import android.app.Activity
import android.app.Application
import android.content.pm.PackageManager
import android.hardware.camera2.CaptureRequest
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Range
import android.util.Size
import androidx.annotation.OptIn
import androidx.camera.camera2.interop.camera2Interop
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.CameraInfo
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.SessionConfig
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.abs

private const val PERMISSION_REQUEST = 7302

/// Aimed at pictures per second of the sensor.
private const val FRAME_RATE = 15

/// A picture that does not come within this time is answered with nothing.
private const val FRAME_WAIT_MS = 500L

/// Pictures of the back camera for Dart, only while asked for. Nothing is shown,
/// recorded, saved or logged, and no sound is touched.
///
/// A picture is only copied when Dart waits for one; all others are closed at
/// once. All members are used on the main thread, except [waiting].
class CameraFrames :
    FlutterPlugin,
    ActivityAware,
    LifecycleOwner,
    MethodChannel.MethodCallHandler,
    PluginRegistry.RequestPermissionsResultListener,
    Application.ActivityLifecycleCallbacks {

    private val main = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var binding: ActivityPluginBinding? = null
    private var registry = LifecycleRegistry(this)
    private var executor: ExecutorService? = null
    private var provider: ProcessCameraProvider? = null
    private var analysis: ImageAnalysis? = null
    private var bound: SessionConfig? = null
    private var info: CameraInfo? = null

    private var wanted = false
    private var visible = false
    private var starting = 0 // grows with every stop, so that a late start is dropped
    private val startResults = mutableListOf<MethodChannel.Result>()
    private val waiting = AtomicReference<MethodChannel.Result?>(null)
    private val giveUp = Runnable { answerFrame(null) }

    override val lifecycle: Lifecycle get() = registry

    override fun onAttachedToEngine(engine: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(engine.binaryMessenger, "navi/camera").also { it.setMethodCallHandler(this) }
    }

    override fun onDetachedFromEngine(engine: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onAttachedToActivity(activity: ActivityPluginBinding) {
        binding = activity
        registry = LifecycleRegistry(this)
        registry.currentState = Lifecycle.State.CREATED
        executor = Executors.newSingleThreadExecutor()
        activity.addRequestPermissionsResultListener(this)
        activity.activity.application.registerActivityLifecycleCallbacks(this)
    }

    override fun onDetachedFromActivity() {
        val old = binding ?: return
        stop()
        old.removeRequestPermissionsResultListener(this)
        old.activity.application.unregisterActivityLifecycleCallbacks(this)
        registry.currentState = Lifecycle.State.DESTROYED
        executor?.shutdown()
        executor = null
        provider = null
        visible = false
        binding = null
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onReattachedToActivityForConfigChanges(activity: ActivityPluginBinding) =
        onAttachedToActivity(activity)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> start(result, call.arguments == true)
            "stop" -> {
                stop()
                result.success(null)
            }
            "frame" -> frame(result)
            else -> result.notImplemented()
        }
    }

    private fun allowed(activity: Activity) =
        activity.checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    /// [ask]: a missing permission may be asked for, else it counts as denied.
    private fun start(result: MethodChannel.Result, ask: Boolean) {
        val activity = binding?.activity ?: return result.success("failed")
        if (analysis != null) return result.success(true)
        if (!ask && !allowed(activity)) return result.success("denied")
        startResults.add(result)
        if (startResults.size > 1) return // answered together with the first
        if (allowed(activity)) {
            open(activity)
        } else {
            activity.requestPermissions(arrayOf(Manifest.permission.CAMERA), PERMISSION_REQUEST)
        }
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray): Boolean {
        if (code != PERMISSION_REQUEST) return false
        val activity = binding?.activity
        if (activity == null || startResults.isEmpty()) return true // stopped meanwhile
        when {
            results.isEmpty() -> answerStart("failed") // the question was interrupted
            results[0] == PackageManager.PERMISSION_GRANTED -> open(activity)
            else -> answerStart("denied")
        }
        return true
    }

    private fun open(activity: Activity) {
        val mine = starting
        val context = activity.applicationContext
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            if (mine != starting) return@addListener
            try {
                bind(future.get())
                answerStart(true)
            } catch (_: Exception) {
                unbind()
                answerStart("failed")
            }
        }, ContextCompat.getMainExecutor(context))
    }

    @OptIn(ExperimentalCamera2Interop::class)
    private fun bind(cameras: ProcessCameraProvider) {
        val selector = CameraSelector.DEFAULT_BACK_CAMERA
        val camera = cameras.getCameraInfo(selector)
        val builder = ImageAnalysis.Builder()
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .setResolutionSelector(
                ResolutionSelector.Builder()
                    .setAspectRatioStrategy(AspectRatioStrategy.RATIO_16_9_FALLBACK_AUTO_STRATEGY)
                    .setResolutionStrategy(
                        ResolutionStrategy(
                            Size(1920, 1080),
                            ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER,
                        ),
                    )
                    .build(),
            )
        val use = builder.build()
        use.setAnalyzer(executor!!, ::analyze)
        wanted = true
        provider = cameras
        info = camera
        analysis = use
        val session = SessionConfig.Builder(use)
        frameRate(camera)?.let { range ->
            session.camera2Interop { setCaptureRequestOption(CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE, range) }
        }
        val config = session.build()
        bound = config
        cameras.bindToLifecycle(this, selector, config)
        update()
    }

    /// The range of the camera closest to [FRAME_RATE]; a fixed one before a wider one.
    private fun frameRate(camera: CameraInfo): Range<Int>? =
        camera.supportedFrameRateRanges.minByOrNull { abs(it.upper - FRAME_RATE) * 100 + it.upper - it.lower }

    private fun stop() {
        starting++
        unbind()
        update()
        answerFrame(null)
        answerStart("failed") // only if a start was still under way
    }

    private fun unbind() {
        analysis?.clearAnalyzer()
        bound?.let { provider?.unbind(it) }
        bound = null
        analysis = null
        info = null
        wanted = false
    }

    /// The camera runs only while wanted and Navi is visible.
    private fun update() {
        if (registry.currentState == Lifecycle.State.DESTROYED) return
        registry.currentState = if (wanted && visible) Lifecycle.State.RESUMED else Lifecycle.State.CREATED
    }

    private fun answerStart(answer: Any) {
        val results = startResults.toList()
        startResults.clear()
        results.forEach { it.success(answer) }
    }

    /// Answers with the next picture of the camera, which is the newest one.
    private fun frame(result: MethodChannel.Result) {
        if (analysis == null || !visible) return result.success(null)
        answerFrame(null) // an older question that is still open
        waiting.set(result)
        main.postDelayed(giveUp, FRAME_WAIT_MS)
    }

    private fun answerFrame(picture: Map<String, Any>?) {
        main.removeCallbacks(giveUp)
        waiting.getAndSet(null)?.success(picture)
    }

    /// On the camera thread. The picture is always given back at once.
    private fun analyze(image: ImageProxy) {
        image.use {
            val asked = waiting.get() ?: return
            val picture = try {
                copy(it)
            } catch (_: RuntimeException) {
                null
            }
            main.post { if (waiting.get() === asked) answerFrame(picture?.plus("rotation" to rotation())) }
        }
    }

    private fun copy(image: ImageProxy): Map<String, Any> {
        val (y, u, v) = image.planes.map { plane ->
            val buffer = plane.buffer
            ByteArray(buffer.remaining()).also { buffer.get(it) }
        }
        return mapOf(
            "y" to y,
            "u" to u,
            "v" to v,
            "width" to image.width,
            "height" to image.height,
            "yStride" to image.planes[0].rowStride,
            "uvStride" to image.planes[1].rowStride,
            "uvPixelStride" to image.planes[1].pixelStride,
        )
    }

    /// Degrees clockwise until the picture is upright, for the display as it is turned now.
    @Suppress("DEPRECATION")
    private fun rotation(): Int {
        val display = binding?.activity?.windowManager?.defaultDisplay ?: return 0
        return info?.getSensorRotationDegrees(display.rotation) ?: 0
    }

    override fun onActivityStarted(activity: Activity) = show(activity, true)

    override fun onActivityStopped(activity: Activity) = show(activity, false)

    private fun show(activity: Activity, on: Boolean) {
        if (activity !== binding?.activity) return
        visible = on
        if (!on) answerFrame(null)
        update()
    }

    override fun onActivityCreated(activity: Activity, state: Bundle?) {}

    override fun onActivityResumed(activity: Activity) {}

    override fun onActivityPaused(activity: Activity) {}

    override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) {}

    override fun onActivityDestroyed(activity: Activity) {}
}
