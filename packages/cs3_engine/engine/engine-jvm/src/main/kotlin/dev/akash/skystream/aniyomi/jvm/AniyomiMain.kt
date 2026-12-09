package dev.akash.skystream.aniyomi.jvm

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import java.io.File
import java.io.FileDescriptor
import java.io.FileOutputStream
import java.io.PrintStream
import kotlin.system.exitProcess

/**
 * Desktop entry point for the Aniyomi extension engine:
 *
 *   --stdio <dataDir>   one JSON request per stdin line, one response per
 *                       stdout line; events (lines without an id) go out on
 *                       stdout between responses — the same framing
 *                       `dev.akash.cs3engine.jvm.MainKt` speaks, so the
 *                       transport on the Dart side is shared in spirit.
 *
 * The engine itself is [AniyomiProtocol], shared with the iOS embedded VM.
 */
fun main(args: Array<String>) {
    // Stdout carries protocol messages only; extensions and the engine println freely.
    val protocol = PrintStream(FileOutputStream(FileDescriptor.out), true, "UTF-8")
    // Logs in UTF-8 too: on Windows stderr otherwise uses the ANSI code page.
    System.setErr(PrintStream(FileOutputStream(FileDescriptor.err), true, "UTF-8"))
    System.setOut(System.err)

    when (args.getOrNull(0)) {
        "--stdio" -> serveStdio(File(args[1]), protocol)
        else -> {
            System.err.println("usage: --stdio <dataDir>")
            exitProcess(2)
        }
    }
    exitProcess(0)
}

private fun serveStdio(dataDir: File, protocol: PrintStream) {
    AniyomiProtocol.start(dataDir) { line ->
        // No id: the Dart side routes id-less lines to the events stream.
        synchronized(protocol) { protocol.println(line) }
    }

    val requests = SupervisorJob()
    // IO, not Default: each request blocks its thread for a whole network
    // round trip, and Default has one thread per core — a Home page's
    // concurrent rows would queue behind each other and starve the engine's
    // own CPU work.
    val scope = CoroutineScope(requests + Dispatchers.IO)
    System.`in`.bufferedReader(Charsets.UTF_8).forEachLine { line ->
        if (line.isBlank()) return@forEachLine
        scope.launch {
            val response = AniyomiProtocol.respond(line)
            synchronized(protocol) { protocol.println(response) }
        }
    }
    // stdin closed: the app has gone. Finish what was asked, briefly: an
    // extension stuck in a call must not keep the process alive.
    val pending = requests.children.toList()
    kotlinx.coroutines.runBlocking {
        kotlinx.coroutines.withTimeoutOrNull(5_000) { pending.forEach { it.join() } }
    }
}
