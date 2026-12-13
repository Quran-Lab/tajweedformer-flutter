package ai.quranlab.tajweedformer.flutter

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.isActive
import java.util.concurrent.CopyOnWriteArraySet

/**
 * The model's download as the plugin runs it (plugin 4.2.2), on the SDK's calls only:
 *
 * - [model]: `client.model(onProgress:)` runs the download with progress only when there is one to run. A model that
 *   is open ([loaded]) comes back at once, and a build the SDK has on the device ([onDevice], the SDK's `storage`)
 *   opens with no prefetch ahead of it; neither reports progress. 4.2.1 ran `prefetch` first in every case, which
 *   refreshes the signed config and downloads a newer build inside the call before the model opened.
 * - [call]: each `model()` and `prefetch()` call runs as a job of its own in [scope], so [cancelAll] can cancel it. The
 *   Android SDK runs its downloads interruptibly: a cancelled coroutine interrupts the transfer, the files fetched so
 *   far stay on the device, and the next call resumes them. The cancelled call ends with `cancelled`.
 */
internal class Downloads(private val scope: CoroutineScope) {
    private val jobs = CopyOnWriteArraySet<Job>()

    /** The calls running now (tests). */
    val running: Int get() = jobs.size

    /** [body] as a job [cancelAll] can end; a call it ended throws the plugin's `cancelled`. */
    suspend fun <T> call(body: suspend () -> T): T {
        val job = scope.async(start = CoroutineStart.LAZY) { body() }
        jobs += job
        try {
            job.start()
            return job.await()
        } catch (e: CancellationException) {
            // the job was cancelled while this call still waits for it: the app's cancelDownload, not the channel's
            if (job.isCancelled && currentCoroutineContext().isActive) throw PluginErrors.cancelled()
            throw e
        } finally {
            jobs -= job
        }
    }

    /** `client.model()`: the download with progress first only when there is one to run, then the SDK's open. */
    suspend fun <M> model(progress: Boolean, loaded: () -> Boolean, onDevice: suspend () -> Boolean,
                          prefetch: suspend () -> Unit, open: suspend () -> M): M = call {
        if (progress && !loaded() && !onDevice()) prefetch()
        open()
    }

    /** Cancels every call running now and returns once each has ended. */
    suspend fun cancelAll() {
        val now = jobs.toList()
        for (j in now) j.cancel()
        for (j in now) j.join()
    }
}
