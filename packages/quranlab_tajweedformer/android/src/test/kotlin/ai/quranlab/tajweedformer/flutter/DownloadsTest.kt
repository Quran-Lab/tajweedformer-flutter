package ai.quranlab.tajweedformer.flutter

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.runInterruptible
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicLong
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.test.fail

/**
 * Plugin 4.2.2: `client.model(onProgress:)` runs a download only when there is one to run, and
 * `client.cancelDownload()` ends the `model()` and `prefetch()` calls running now, with `cancelled`, leaving what was
 * downloaded for the next call. The SDK is a stand-in here: [Sdk] downloads the way the Android SDK does (a blocking
 * transfer inside `runInterruptible` on Dispatchers.IO, its bytes kept in a part file the next call resumes from).
 */
class DownloadsTest {
    private fun pluginScope(uncaught: MutableList<Throwable>) =
        CoroutineScope(SupervisorJob() + Dispatchers.Default + CoroutineExceptionHandler { _, e -> uncaught += e })

    /** The Android SDK's download as the plugin sees it: interruptible, resumable from what it kept. */
    private class Sdk(val total: Long = 64) {
        val kept = AtomicLong(0)
        val requested = AtomicLong(0)
        val calls = CopyOnWriteArrayList<String>()
        val first = CompletableDeferred<Unit>()

        suspend fun prefetch() = withContext(Dispatchers.IO) {
            calls += "prefetch from ${kept.get()}"
            runInterruptible {
                while (kept.get() < total) {
                    Thread.sleep(20) // a piece in flight; an interrupt ends the transfer here
                    requested.incrementAndGet()
                    kept.incrementAndGet()
                    first.complete(Unit)
                }
            }
        }

        suspend fun model(): String {
            calls += "model"
            if (kept.get() < total) prefetch()
            return "4.0.0"
        }
    }

    @Test
    fun aLoadedModelComesBackWithNoPrefetch() = runBlocking {
        val sdk = Sdk()
        val d = Downloads(pluginScope(CopyOnWriteArrayList()))
        val asked = CopyOnWriteArrayList<String>()
        val m = d.model(progress = true, loaded = { true }, onDevice = { asked += "storage"; false },
            prefetch = { sdk.prefetch() }, open = { sdk.calls += "open"; "4.0.0" })
        assertEquals("4.0.0", m)
        assertEquals(listOf("open"), sdk.calls.toList())
        assertEquals(emptyList(), asked.toList(), "an open model needs no look at the storage either")
    }

    @Test
    fun aModelOnTheDeviceOpensWithNoPrefetchAndNoNetwork() = runBlocking {
        val sdk = Sdk().apply { kept.set(total) }
        val d = Downloads(pluginScope(CopyOnWriteArrayList()))
        val m = d.model(progress = true, loaded = { false }, onDevice = { true },
            prefetch = { sdk.prefetch() }, open = { sdk.model() })
        assertEquals("4.0.0", m)
        assertEquals(listOf("model"), sdk.calls.toList())
        assertEquals(0L, sdk.requested.get(), "nothing was requested")
    }

    @Test
    fun withNothingOnTheDeviceTheDownloadWithProgressRunsFirst() = runBlocking {
        val sdk = Sdk(total = 3)
        val d = Downloads(pluginScope(CopyOnWriteArrayList()))
        d.model(progress = true, loaded = { false }, onDevice = { false }, prefetch = { sdk.prefetch() }, open = { sdk.model() })
        assertEquals(listOf("prefetch from 0", "model"), sdk.calls.toList())
        assertEquals(3L, sdk.requested.get())
    }

    @Test
    fun withoutProgressTheSdkOpensItAlone() = runBlocking {
        val sdk = Sdk(total = 2)
        val d = Downloads(pluginScope(CopyOnWriteArrayList()))
        var looked = false
        d.model(progress = false, loaded = { false }, onDevice = { looked = true; false }, prefetch = { sdk.prefetch() }, open = { sdk.model() })
        assertFalse(looked)
        assertEquals(listOf("model", "prefetch from 0"), sdk.calls.toList())
    }

    @Test
    fun cancelStopsTheDownloadAndALaterCallResumesIt() = runBlocking {
        val uncaught = CopyOnWriteArrayList<Throwable>()
        val sdk = Sdk(total = 64)
        val d = Downloads(pluginScope(uncaught))
        val first = async(Dispatchers.Default) {
            try {
                d.call { sdk.prefetch() }
                null
            } catch (e: FlutterError) {
                e
            }
        }
        withTimeout(10_000) { sdk.first.await() }
        withTimeout(10_000) { d.cancelAll() }
        val e = withTimeout(10_000) { first.await() } ?: fail("the cancelled call returned")
        assertEquals("cancelled", e.code)
        assertEquals(0, d.running)
        // the transfer stopped: no byte after the cancel returned
        val stoppedAt = sdk.kept.get()
        Thread.sleep(150)
        assertEquals(stoppedAt, sdk.kept.get())
        assertTrue(stoppedAt in 1 until sdk.total)
        // the next call resumes from what was kept, and asks only for the rest
        withTimeout(10_000) { d.call { sdk.prefetch() } }
        assertEquals(listOf("prefetch from 0", "prefetch from $stoppedAt"), sdk.calls.toList())
        assertEquals(sdk.total, sdk.kept.get())
        assertEquals(sdk.total, sdk.requested.get())
        assertEquals(emptyList(), uncaught.toList())
    }

    @Test
    fun cancelEndsAModelCallInItsDownloadToo() = runBlocking {
        val sdk = Sdk(total = 64)
        val d = Downloads(pluginScope(CopyOnWriteArrayList()))
        val call = async(Dispatchers.Default) {
            runCatching { d.model(progress = true, loaded = { false }, onDevice = { false }, prefetch = { sdk.prefetch() }, open = { sdk.model() }) }
        }
        withTimeout(10_000) { sdk.first.await() }
        withTimeout(10_000) { d.cancelAll() }
        val r = withTimeout(10_000) { call.await() }
        assertEquals("cancelled", (r.exceptionOrNull() as? FlutterError)?.code)
        assertEquals(listOf("prefetch from 0"), sdk.calls.toList(), "the open never ran")
    }

    @Test
    fun cancelWithNothingRunningDoesNothing() = runBlocking {
        val d = Downloads(pluginScope(CopyOnWriteArrayList()))
        withTimeout(10_000) { d.cancelAll() }
        assertEquals("4.0.0", d.call { "4.0.0" })
    }

    @Test
    fun aFailureOfTheSdkIsItsOwnErrorNotCancelled() = runBlocking {
        val d = Downloads(pluginScope(CopyOnWriteArrayList()))
        val e = runCatching { d.call<Unit> { throw FlutterError("download_failed", "m", null) } }.exceptionOrNull()
        assertEquals("download_failed", (e as? FlutterError)?.code)
    }
}
