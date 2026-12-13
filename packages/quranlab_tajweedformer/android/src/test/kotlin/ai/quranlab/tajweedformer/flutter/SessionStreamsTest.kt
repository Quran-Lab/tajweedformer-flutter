package ai.quranlab.tajweedformer.flutter

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.joinAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/**
 * tajweedformer-flutter#1: a take's streams end without taking the app's process down. The Android SDK's chunks flow
 * ends by throwing (`cancelled` after cancel(), the take's error when it fails); [collectToEnd] ends the collection
 * there, as the iOS plugin's streams end, under the same kind of scope the plugin uses (a SupervisorJob on
 * Dispatchers.Default). An uncaught exception here is what Android turned into a FATAL EXCEPTION. A cancellation from
 * outside (the plugin going away) still cancels.
 */
class SessionStreamsTest {
    /** The SDK's terminal error as the flow throws it (its type is the SDK's; any non-cancellation error behaves so). */
    private class TakeError(code: String) : RuntimeException("TajweedError($code)")

    private fun <T> endsWith(items: List<T>, error: Throwable?) = flow {
        for (i in items) emit(i)
        if (error != null) throw error
    }

    /** The plugin's scope, with a handler that records what would otherwise reach Android's uncaught handler. */
    private fun pluginScope(uncaught: MutableList<Throwable>) =
        CoroutineScope(SupervisorJob() + Dispatchers.Default + CoroutineExceptionHandler { _, e -> uncaught += e })

    @Test
    fun aCancelledTakeEndsItsStreamsAndNothingIsUncaught() = runBlocking {
        val uncaught = CopyOnWriteArrayList<Throwable>()
        val scope = pluginScope(uncaught)
        val got = CopyOnWriteArrayList<Int>()
        val closed = CompletableDeferred<Unit>()
        // as SessionHost's collector: both streams in child coroutines, then the closing step
        val collector = scope.launch {
            val chunks = launch { collectToEnd(endsWith(listOf(1, 2), TakeError("cancelled"))) { got += it } }
            val events = launch { collectToEnd(endsWith(listOf(10), null)) { got += it } }
            try {
                joinAll(chunks, events)
            } finally {
                closed.complete(Unit)
            }
        }
        withTimeout(10_000) { collector.join() }
        assertTrue(closed.isCompleted)
        assertFalse(collector.isCancelled)
        assertEquals(listOf(1, 2, 10), got.sorted())
        assertEquals(emptyList(), uncaught.toList())
    }

    @Test
    fun aTakeThatFailsEndsItsStreamsToo() = runBlocking {
        val uncaught = CopyOnWriteArrayList<Throwable>()
        val scope = pluginScope(uncaught)
        val job = scope.launch { collectToEnd(endsWith(listOf(1), TakeError("engine_failed"))) {} }
        withTimeout(10_000) { job.join() }
        assertFalse(job.isCancelled)
        assertEquals(emptyList(), uncaught.toList())
    }

    @Test
    fun theSameStreamsWithoutCollectToEndAreWhatCrashed() = runBlocking {
        // the plain collect of 4.2.1: the error leaves the coroutine uncaught (Android's handler kills the process)
        val uncaught = CopyOnWriteArrayList<Throwable>()
        val scope = pluginScope(uncaught)
        val job = scope.launch { launch { endsWith(listOf(1), TakeError("cancelled")).collect {} } }
        withTimeout(10_000) { job.join() }
        assertEquals(1, uncaught.size)
        assertTrue(uncaught[0] is TakeError)
    }

    @Test
    fun aCancellationFromOutsideStillCancels() = runBlocking {
        val uncaught = CopyOnWriteArrayList<Throwable>()
        val scope = pluginScope(uncaught)
        val started = CompletableDeferred<Unit>()
        val job = scope.launch {
            collectToEnd(flow<Int> { started.complete(Unit); awaitCancellation() }) {}
            // reached only if the cancellation were swallowed
            uncaught += IllegalStateException("the collection went on after its cancellation")
        }
        withTimeout(10_000) { started.await() }
        withTimeout(10_000) { job.cancelAndJoin() }
        assertTrue(job.isCancelled)
        assertEquals(emptyList(), uncaught.toList())
    }
}
