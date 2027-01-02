package io.github.delorienc.navi

import android.Manifest
import android.app.Activity
import android.app.Application
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraMetadata
import android.hardware.camera2.CaptureRequest
import android.hardware.camera2.CaptureResult
import android.hardware.camera2.TotalCaptureResult
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Range
import android.util.Size
import androidx.annotation.OptIn
import androidx.camera.camera2.interop.Camera2CameraControl
import androidx.camera.camera2.interop.Camera2CameraInfo
import androidx.camera.camera2.interop.Camera2Interop
import androidx.camera.camera2.interop.CaptureRequestOptions
import androidx.camera.camera2.interop.camera2Interop
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.Camera
import androidx.camera.core.CameraInfo
import androidx.camera.core.CameraSelector
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.SessionConfig
import androidx.camera.core.SurfaceOrientedMeteringPointFactory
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
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.abs

private const val PERMISSION_REQUEST = 7302

/// Aimed at pictures per second of the sensor.
private const val FRAME_RATE = 30

/// The part of the upright picture that is given to Dart, from the top: below it
/// are the road in front of the car and the dashboard, never a sign.
private const val UPPER = 0.6

/// Longer than this no camera needs to focus.
private const val FOCUS_WAIT_S = 3L

private const val NANOS = 1_000_000_000L

/// A picture that does not come within this time is answered with nothing.
private const val FRAME_WAIT_MS = 500L

/// Pictures of the back camera for Dart, only while asked for. Nothing is shown,
/// recorded, saved or logged here, and no sound is touched.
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

    @Volatile
    private var pace: ReadingPace? = null
    private val photos = SignPhotos()
    private var provider: ProcessCameraProvider? = null
    private var analysis: ImageAnalysis? = null
    private var bound: SessionConfig? = null
    private var camera: Camera? = null

    /// The distance the lens is kept at, in dioptres; null: the camera focuses by itself.
    private var focus: Float? = null
    @Volatile private var turned = 0 // the rotation when a picture was asked for
    private var focusing = 0 // grows with every tap, so that an older answer is dropped

    /// How long and at which sensitivity each picture is exposed; null: the camera decides.
    private var exposure: Exposure? = null

    /// Where the lens is and how the last picture was exposed, written on a camera thread.
    @Volatile private var lens: Float? = null
    @Volatile private var exposed: Exposure? = null

    private var wanted = false
    private var visible = false
    private var starting = 0 // grows with every stop, so that a late start is dropped
    private val startResults = mutableListOf<MethodChannel.Result>()
    private val waiting = AtomicReference<Asked?>(null)
    private val giveUp = Runnable { answerFrame(null) }

    /// Dart waits for a picture with every [step]-th pixel, or with [arch] for the signs in
    /// one, the limits or [all].
    private class Asked(
        val result: MethodChannel.Result,
        val step: Int = 1,
        val arch: DoubleArray? = null,
        val all: Boolean = false,
    )

    private class Exposure(val nanos: Long, val iso: Int)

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
        val reading = ReadingPace(activity.activity.applicationContext)
        pace = reading
        executor = reading.thread()
        activity.addRequestPermissionsResultListener(this)
        activity.activity.application.registerActivityLifecycleCallbacks(this)
    }

    override fun onDetachedFromActivity() {
        val old = binding ?: return
        stop()
        old.removeRequestPermissionsResultListener(this)
        old.activity.application.unregisterActivityLifecycleCallbacks(this)
        registry.currentState = Lifecycle.State.DESTROYED
        pace?.let { old -> executor?.execute(old::close) }
        executor?.shutdown()
        executor = null
        pace = null
        provider = null
        visible = false
        binding = null
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onReattachedToActivityForConfigChanges(activity: ActivityPluginBinding) =
        onAttachedToActivity(activity)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                focus = call.argument<Double>("focus")?.toFloat()
                exposure = null
                start(result, call.argument<Boolean>("ask") == true)
            }
            "stop" -> {
                stop()
                result.success(null)
            }
            "frame" -> ask(Asked(result, (call.argument<Int>("step") ?: 1).coerceIn(1, 8)))
            "look" -> ask(Asked(result, 1, call.argument<DoubleArray>("arch"), call.argument<Boolean>("all") == true))
            "photo" -> result.success(photos.get(call.argument<Int>("id")!!))
            "tune" -> tune(call, result)
            "focus" -> focusAt(call.argument<Double>("x")!!, call.argument<Double>("y")!!, result)
            else -> result.notImplemented()
        }
    }

    private fun allowed(activity: Activity) =
        activity.checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    /// [ask]: a missing permission may be asked for, else it counts as denied.
    private fun start(result: MethodChannel.Result, ask: Boolean) {
        val activity = binding?.activity ?: return result.success("failed")
        if (analysis != null) {
            keep()
            return result.success(true)
        }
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
        val about = cameras.getCameraInfo(selector)
        val builder = ImageAnalysis.Builder()
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .setResolutionSelector(
                ResolutionSelector.Builder()
                    .setAspectRatioStrategy(AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY)
                    .setResolutionStrategy(
                        ResolutionStrategy(
                            Size(3264, 2448), // a sign 25 m away is then some 55 pixels wide
                            ResolutionStrategy.FALLBACK_RULE_CLOSEST_LOWER_THEN_HIGHER,
                        ),
                    )
                    .build(),
            )
        Camera2Interop.Extender(builder).setSessionCaptureCallback(
            object : CameraCaptureSession.CaptureCallback() {
                override fun onCaptureCompleted(
                    session: CameraCaptureSession,
                    request: CaptureRequest,
                    result: TotalCaptureResult,
                ) {
                    lens = result.get(CaptureResult.LENS_FOCUS_DISTANCE)
                    val nanos = result.get(CaptureResult.SENSOR_EXPOSURE_TIME)
                    val iso = result.get(CaptureResult.SENSOR_SENSITIVITY)
                    exposed = if (nanos == null || iso == null) null else Exposure(nanos, iso)
                }
            },
        )
        val use = builder.build()
        use.setAnalyzer(executor!!, ::analyze)
        wanted = true
        provider = cameras
        analysis = use
        val session = SessionConfig.Builder(use)
        session.camera2Interop {
            frameRate(about)?.let { setCaptureRequestOption(CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE, it) }
        }
        val config = session.build()
        bound = config
        camera = cameras.bindToLifecycle(this, selector, config)
        keep()
        update()
    }

    /// The range of the camera closest to [FRAME_RATE]; a fixed one before a wider one.
    private fun frameRate(camera: CameraInfo): Range<Int>? =
        camera.supportedFrameRateRanges.minByOrNull { abs(it.upper - FRAME_RATE) * 100 + it.upper - it.lower }

    /// Keeps the lens at [focus] and the light as [exposure] says; what is null the camera
    /// decides by itself.
    @OptIn(ExperimentalCamera2Interop::class)
    private fun keep() {
        val control = Camera2CameraControl.from(camera?.cameraControl ?: return)
        val options = CaptureRequestOptions.Builder()
        focus?.takeIf { canKeep(camera!!) }?.let {
            options.setCaptureRequestOption(CaptureRequest.CONTROL_AF_MODE, CameraMetadata.CONTROL_AF_MODE_OFF)
            options.setCaptureRequestOption(CaptureRequest.LENS_FOCUS_DISTANCE, it)
        }
        exposure?.let {
            options.setCaptureRequestOption(CaptureRequest.CONTROL_AE_MODE, CameraMetadata.CONTROL_AE_MODE_OFF)
            options.setCaptureRequestOption(CaptureRequest.SENSOR_EXPOSURE_TIME, it.nanos)
            options.setCaptureRequestOption(CaptureRequest.SENSOR_SENSITIVITY, it.iso)
            options.setCaptureRequestOption(CaptureRequest.SENSOR_FRAME_DURATION, NANOS / FRAME_RATE)
        }
        control.setCaptureRequestOptions(options.build())
    }

    /// Dart has seen how bright and sharp the pictures are: "nanos" and "iso" for the
    /// light, "focus" for the lens; what is missing the camera decides by itself.
    @OptIn(ExperimentalCamera2Interop::class)
    private fun tune(call: MethodCall, result: MethodChannel.Result) {
        val camera = camera ?: return result.success(null)
        val about = Camera2CameraInfo.from(camera.cameraInfo)
        val nanos = call.argument<Number>("nanos")?.toLong()
        val iso = call.argument<Int>("iso")
        val times = about.getCameraCharacteristic(CameraCharacteristics.SENSOR_INFO_EXPOSURE_TIME_RANGE)
        val isos = about.getCameraCharacteristic(CameraCharacteristics.SENSOR_INFO_SENSITIVITY_RANGE)
        val can = about.getCameraCharacteristic(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES)
            ?.contains(CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_SENSOR) == true
        exposure = if (nanos == null || iso == null || times == null || isos == null || !can) {
            null
        } else {
            Exposure(times.clamp(nanos), isos.clamp(iso))
        }
        focus = call.argument<Double>("focus")?.toFloat()?.takeIf { canKeep(camera) }
        keep()
        result.success(null)
    }

    /// Whether this camera can keep its lens at a distance.
    @OptIn(ExperimentalCamera2Interop::class)
    private fun canKeep(camera: Camera): Boolean {
        val about = Camera2CameraInfo.from(camera.cameraInfo)
        val modes = about.getCameraCharacteristic(CameraCharacteristics.CONTROL_AF_AVAILABLE_MODES)
        val nearest = about.getCameraCharacteristic(CameraCharacteristics.LENS_INFO_MINIMUM_FOCUS_DISTANCE) ?: 0f
        return nearest > 0 && modes?.contains(CameraMetadata.CONTROL_AF_MODE_OFF) == true
    }

    /// Focuses on the place [x], [y] (shares of the picture Dart gets) and keeps the
    /// lens there. Answers with its distance, null if it did not get sharp.
    private fun focusAt(x: Double, y: Double, result: MethodChannel.Result) {
        val mine = ++focusing
        val camera = camera ?: return result.success(null)
        val size = analysis?.resolutionInfo?.resolution ?: return result.success(null)
        focus = null
        keep()
        if (!canKeep(camera)) return result.success(null)
        val cut = upper(size.width, size.height, rotation())
        val point = SurfaceOrientedMeteringPointFactory(size.width.toFloat(), size.height.toFloat(), analysis!!)
            .createPoint((cut.x + x * cut.width).toFloat(), (cut.y + y * cut.height).toFloat())
        val action = FocusMeteringAction.Builder(point, FocusMeteringAction.FLAG_AF)
            .setAutoCancelDuration(FOCUS_WAIT_S + 2, TimeUnit.SECONDS)
            .build()
        val done = camera.cameraControl.startFocusAndMetering(action)
        done.addListener({
            val sharp = try {
                done.get().isFocusSuccessful
            } catch (_: Exception) {
                false
            }
            val distance = lens
            if (mine != focusing || this.camera !== camera || !sharp || distance == null) {
                result.success(null)
            } else {
                focus = distance
                keep()
                result.success(distance.toDouble())
            }
        }, ContextCompat.getMainExecutor(binding!!.activity))
    }

    private fun stop() {
        starting++
        unbind()
        photos.clear()
        update()
        answerFrame(null)
        answerStart("failed") // only if a start was still under way
    }

    private fun unbind() {
        analysis?.clearAnalyzer()
        bound?.let { provider?.unbind(it) }
        bound = null
        analysis = null
        camera = null
        lens = null
        exposed = null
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
    private fun ask(asked: Asked) {
        if (analysis == null || !visible) return asked.result.success(null)
        answerFrame(null) // an older question that is still open
        turned = rotation()
        waiting.set(asked)
        main.postDelayed(giveUp, FRAME_WAIT_MS)
    }

    private fun answerFrame(picture: Map<String, Any?>?) {
        main.removeCallbacks(giveUp)
        waiting.getAndSet(null)?.result?.success(picture)
    }

    /// On the camera thread. The picture is always given back at once.
    private fun analyze(image: ImageProxy) {
        image.use {
            val asked = waiting.get() ?: return
            val turn = turned
            val picture = try {
                if (asked.arch == null) {
                    copy(it, asked.step, turn)
                } else {
                    // Reading takes its time; a newer question keeps its limit.
                    main.post { if (waiting.get() === asked) main.removeCallbacks(giveUp) }
                    look(it, asked.arch, asked.all, turn)
                }
            } catch (_: RuntimeException) {
                null
            }
            main.post { if (waiting.get() === asked) answerFrame(picture) }
        }
    }

    private class Part(val x: Int, val y: Int, val width: Int, val height: Int)

    /// The upper part of the upright picture, in pixels of the sensor; all even.
    private fun upper(width: Int, height: Int, rotation: Int): Part {
        val wide = (width * UPPER).toInt() / 2 * 2
        val high = (height * UPPER).toInt() / 2 * 2
        return when (rotation) {
            90 -> Part(0, 0, wide, height)
            180 -> Part(0, height - high, width, high)
            270 -> Part(width - wide, 0, wide, height)
            else -> Part(0, 0, width, high)
        }
    }

    /// The signs in the picture, and how it was taken. Their places are those in the part
    /// that [copy] gives.
    private fun look(image: ImageProxy, arch: DoubleArray, all: Boolean, rotation: Int): Map<String, Any?>? {
        val (read, pace) = (pace ?: return null).measure {
            val numbers = SignReader.look(image, rotation, arch, all) ?: return@measure null
            numbers to SignReader.cuts(image, rotation, numbers)
        }
        val (numbers, cuts) = read ?: return null
        val cut = upper(image.width, image.height, rotation)
        val looks = numbers.copyOfRange(SignReader.SIGHT, numbers.size)
        for (i in looks.indices step SignReader.LOOK) {
            looks[i] -= cut.x
            looks[i + 1] -= cut.y
        }
        return mapOf(
            "looks" to looks,
            "cuts" to cuts,
            "photo" to photos.take(image, rotation, arch, numbers),
            "light" to numbers[0].toDouble(),
            "sharp" to numbers[1].toDouble(),
            "grain" to numbers[2].toDouble(),
            "width" to cut.width,
            "height" to cut.height,
            "rotation" to rotation,
            "nanos" to exposed?.nanos,
            "iso" to exposed?.iso,
            "lens" to lens?.toDouble(),
        ) + pace
    }

    private fun copy(image: ImageProxy, step: Int, rotation: Int): Map<String, Any> {
        val cut = upper(image.width, image.height, rotation)
        val width = cut.width / step / 2 * 2
        val height = cut.height / step / 2 * 2
        val (y, u, v) = image.planes
        return mapOf(
            "y" to pick(y, cut.x, cut.y, width, height, step),
            "u" to pick(u, cut.x / 2, cut.y / 2, width / 2, height / 2, step),
            "v" to pick(v, cut.x / 2, cut.y / 2, width / 2, height / 2, step),
            "width" to width,
            "height" to height,
            "yStride" to width,
            "uvStride" to width / 2,
            "uvPixelStride" to 1,
            "rotation" to rotation,
        )
    }

    /// Every [step]-th value of a plane, row after row without gaps.
    private fun pick(plane: ImageProxy.PlaneProxy, x: Int, y: Int, width: Int, height: Int, step: Int): ByteArray {
        val from = plane.buffer.duplicate()
        val apart = plane.pixelStride * step
        val out = ByteArray(width * height)
        val line = ByteArray((width - 1) * apart + 1)
        for (row in 0 until height) {
            from.position((y + row * step) * plane.rowStride + x * plane.pixelStride)
            if (apart == 1) {
                from.get(out, row * width, width)
            } else {
                from.get(line)
                var at = 0
                for (i in row * width until (row + 1) * width) {
                    out[i] = line[at]
                    at += apart
                }
            }
        }
        return out
    }

    /// Degrees clockwise until the picture is upright, for the display as it is turned now.
    @Suppress("DEPRECATION")
    private fun rotation(): Int {
        val display = binding?.activity?.windowManager?.defaultDisplay ?: return 0
        return camera?.cameraInfo?.getSensorRotationDegrees(display.rotation) ?: 0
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
