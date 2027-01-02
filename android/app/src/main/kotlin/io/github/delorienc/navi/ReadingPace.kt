package io.github.delorienc.navi

import android.content.Context
import android.os.Build
import android.os.Debug
import android.os.PerformanceHintManager
import android.os.PowerManager
import android.os.Process
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/// Keeps the thread that reads signs quick. It works for a tenth of a second and then
/// rests; seeing that, Android may move it to the slow cores, where a picture takes five
/// times as long and signs go by unread. All members are used on that thread, except
/// [thread].
class ReadingPace(private val context: Context) {
    private var hints: PerformanceHintManager.Session? = null
    private var asked = false
    private val power = context.getSystemService(Context.POWER_SERVICE) as PowerManager

    fun thread(): ExecutorService = Executors.newSingleThreadExecutor { work ->
        Thread({
            try {
                Process.setThreadPriority(Process.THREAD_PRIORITY_DISPLAY)
            } catch (_: RuntimeException) {} // then it runs as any other
            work.run()
        }, "sign-reader")
    }

    /// Runs [read] and tells Android how long it took. Gives "ms", how long the thread
    /// really worked ("cpu", ms), how hot the phone is ("heat", 0 to 6) and whether it
    /// saves power ("saver").
    fun <T> measure(read: () -> T): Pair<T, Map<String, Any?>> {
        val began = System.nanoTime()
        val worked = Debug.threadCpuTimeNanos()
        val got = read()
        val took = System.nanoTime() - began
        tell(took)
        return got to mapOf(
            "ms" to (took / NANOS).toInt(),
            "cpu" to ((Debug.threadCpuTimeNanos() - worked) / NANOS).toInt(),
            "heat" to if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) power.currentThermalStatus else null,
            "saver" to power.isPowerSaveMode,
        )
    }

    private fun tell(nanos: Long) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || nanos <= 0) return
        try {
            if (!asked) {
                asked = true
                hints = context.getSystemService(PerformanceHintManager::class.java)
                    ?.createHintSession(intArrayOf(Process.myTid()), TARGET_MS * NANOS)
            }
            hints?.reportActualWorkDuration(nanos)
        } catch (_: RuntimeException) {
            hints = null // a phone without it: the priority is all there is
        }
    }

    /// The thread ends: its hints do, too.
    fun close() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) hints?.close()
        hints = null
    }

    private companion object {
        const val NANOS = 1_000_000L

        /// A picture should be read in this time.
        const val TARGET_MS = 90L
    }
}
