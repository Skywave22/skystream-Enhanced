package dev.akash.skystream.aniyomi.jvm

import android.app.Application
import com.fasterxml.jackson.databind.ObjectMapper
import com.fasterxml.jackson.module.kotlin.jacksonObjectMapper
import dev.akash.skystream.aniyomi.AniyomiCore
import eu.kanade.tachiyomi.network.HttpTrace
import java.io.File

/**
 * The Aniyomi engine as every JVM host sees it: one [start] against a data
 * directory, one [respond] per JSON request line. The desktop sidecar
 * ([AniyomiMain]) and the iOS embedded VM ([AniyomiEmbeddedEntry]) differ only
 * in where the responses and events go — stdio versus JNI.
 *
 * The Android app compiles these engine sources in-process instead; only the
 * loader factory and the transport differ per platform.
 */
object AniyomiProtocol {
    val mapper: ObjectMapper = jacksonObjectMapper()

    @Volatile
    private var started = false

    /**
     * Starts the engine against [dataDir]: the merged trust store, the
     * android-stubs root, the dex→jar class loaders, the core, and the event
     * listener that hands every engine event to [onEvent] as a JSON line.
     * Idempotent — a second call does nothing.
     */
    fun start(dataDir: File, onEvent: (String) -> Unit) {
        if (started) return
        synchronized(this) {
            if (started) return
            installTrustAnchors(dataDir)
            // Where the android-stubs keep state (SharedPreferences, files): rooted
            // at this host's data dir, so Aniyomi files never mix with CloudStream's.
            System.setProperty("cs3.dataDir", dataDir.absolutePath)
            JvmLoaders.install(File(dataDir, "converted"))
            AniyomiCore.setLoaderFactory(JvmLoaders)
            AniyomiCore.init(Application())
            AniyomiCore.setEventListener { event ->
                onEvent(mapper.writeValueAsString(event))
            }
            started = true
        }
    }

    /** One request line → the response line: `{"id":…,"result":…}` or `{"id":…,"error":…}`. */
    fun respond(line: String): String {
        var id: Any? = null
        var method: String? = null
        return try {
            val request = mapper.readTree(line)
            // Echoed exactly as it came: a JSON number stays a number, so the
            // Dart side's id-keyed waiters find their response.
            id = request.get("id")
            method = request.path("method").asText()
            if (method.isEmpty()) throw IllegalArgumentException("request has no method")
            val params: Map<String, Any?> = when {
                request.has("params") && request.get("params").isObject ->
                    mapper.convertValue(
                        request.get("params"),
                        object : com.fasterxml.jackson.core.type.TypeReference<Map<String, Any?>>() {},
                    )
                else -> emptyMap()
            }
            val result = kotlinx.coroutines.runBlocking { AniyomiCore.handle(method, params) }
            // stderr-only diagnostics: a list result that came back empty with no
            // error means selectors matched nothing — the trace says which URLs
            // were hit and how they answered, which is the missing evidence.
            if (result is Map<*, *>) {
                val sections = result["sections"]
                val items = result["items"]
                val empty = (sections as? List<*>)?.any { s ->
                    s is Map<*, *> && (s["items"] as? List<*>)?.isEmpty() == true
                } == true || (items as? List<*>)?.isEmpty() == true
                if (empty) System.err.println("aniyomi: empty result for $method; trace: " + HttpTrace.recent())
            }
            mapper.writeValueAsString(mapOf("id" to id, "result" to result))
        } catch (error: Throwable) {
            // A bare "NullPointerException" says nothing; name the first frames
            // so the message alone points at the parse that died.
            val frames = error.stackTrace.take(2)
                .joinToString(" | ") { "at ${it.className.substringAfterLast('.')}.${it.methodName}" }
            val message = error.message?.let { "$it ($frames)" }
                ?: "${error.javaClass.simpleName} ($frames)"
            // stderr only: the full stack is what turns a protocol error into a fix.
            System.err.println("aniyomi: ${method ?: "?"} failed: $message")
            error.printStackTrace(System.err)
            mapper.writeValueAsString(
                mapOf(
                    "id" to id,
                    "error" to mapOf(
                        "type" to error.javaClass.simpleName,
                        "message" to message,
                    ),
                ),
            )
        }
    }

    /**
     * Let's Encrypt's Generation Y roots (ISRG Root YE/YR, generated 2025-09-03)
     * are not yet in every platform trust store — a JVM built before their
     * inclusion rejects any site serving the direct YE2 chain (chineseanime.vip
     * does), where the phone's fresher store accepts it. Bundle the two roots
     * with the engine and add them to the default trust, so every platform
     * believes the same websites.
     */
    private fun installTrustAnchors(dataDir: File) {
        dataDir.mkdirs()
        val names = listOf("isrg-root-ye.pem", "isrg-root-yr.pem")
        val cf = java.security.cert.CertificateFactory.getInstance("X.509")
        val extra = names.mapNotNull { name ->
            val stream = JvmLoaders::class.java
                .getResourceAsStream("/dev/akash/skystream/aniyomi/jvm/$name")
                ?: return@mapNotNull null
            stream.use { cf.generateCertificate(it) as java.security.cert.X509Certificate }
        }
        if (extra.isEmpty()) return
        val store = java.security.KeyStore.getInstance("PKCS12")
        store.load(null, null)
        val defaultTmf = javax.net.ssl.TrustManagerFactory
            .getInstance("PKIX").apply { init(null as java.security.KeyStore?) }
        var index = 0
        for (manager in defaultTmf.trustManagers) {
            if (manager !is javax.net.ssl.X509TrustManager) continue
            for (issuer in manager.acceptedIssuers) store.setCertificateEntry("d${index++}", issuer)
        }
        // index++ or both roots land on one alias and the second silently
        // overwrites the first — which is how Root YE went missing once.
        for (certificate in extra) store.setCertificateEntry("gen-y-${index++}", certificate)

        // OkHttp does not read SSLContext's default: it builds its own trust
        // manager from the store named by the JSSE system properties (or
        // cacerts). Point those at the merged store, so every stack — OkHttp,
        // HttpURLConnection, raw sockets — believes the same roots.
        val trustStore = File(dataDir, "trust.p12")
        val password = "aniyomi".toCharArray()
        trustStore.outputStream().use { store.store(it, password) }
        System.setProperty("javax.net.ssl.trustStore", trustStore.absolutePath)
        System.setProperty("javax.net.ssl.trustStorePassword", "aniyomi")
        System.setProperty("javax.net.ssl.trustStoreType", "PKCS12")

        // And the JSSE default context, for anything that asks it directly.
        val trustManagers = javax.net.ssl.TrustManagerFactory
            .getInstance("PKIX").apply { init(store) }.trustManagers
        val context = javax.net.ssl.SSLContext.getInstance("TLS")
        context.init(null, trustManagers, null)
        javax.net.ssl.SSLContext.setDefault(context)
        System.err.println("aniyomi: trusted ${extra.size} Generation-Y root(s) the JVM cacerts lack")
    }
}
