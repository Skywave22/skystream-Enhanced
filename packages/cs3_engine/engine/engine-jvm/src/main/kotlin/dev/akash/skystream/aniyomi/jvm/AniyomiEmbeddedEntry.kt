package dev.akash.skystream.aniyomi.jvm

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import java.io.File

/**
 * The engine inside the iOS VM (`Cs3EnginePlugin.m` registers these natives and
 * calls [start] once, on the same data directory the CloudStream engine uses —
 * both engines' android-stubs state shares one root there, as it does on
 * Android, and the shared [AniyomiProtocol] keeps that root from flipping).
 *
 * Requests arrive as JSON through [submit]; the answer — and every engine event —
 * leaves through the `reply`/`emit` natives, which the plugin binds to the
 * `dev.akash.skystream/aniyomi` method channel and its events channel.
 */
object AniyomiEmbeddedEntry {
    // IO: requests block for network round trips (see AniyomiMain).
    private val requests = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    /** Starts the engine against [dataDir]; the plugin calls this once, lazily. */
    @JvmStatic
    fun start(dataDir: String) {
        AniyomiProtocol.start(File(dataDir)) { event -> emit(event) }
    }

    /** Answers [requestJson] on the coroutine pool and hands the line to [reply]. */
    @JvmStatic
    fun submit(token: Long, requestJson: String) {
        requests.launch { reply(token, AniyomiProtocol.respond(requestJson)) }
    }

    /** An engine event, as a JSON line: the plugin pushes it to Dart. */
    @JvmStatic
    external fun emit(event: String)

    /** The response to the request identified by [token], as a JSON line. */
    @JvmStatic
    external fun reply(token: Long, response: String)
}
