package dev.akash.skystream

import android.content.Context
import android.os.Handler
import android.os.Looper
import dev.akash.skystream.aniyomi.AniyomiCore
import dev.akash.skystream.aniyomi.AndroidExtensionLoaders
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * Flutter-side binding for the Aniyomi extension engine.
 *
 * Owns the two channels (`dev.akash.skystream/aniyomi` and its `/events`
 * pair), marshals calls onto the engine's coroutine scope and posts replies
 * and events back on the platform thread — the engine itself
 * ([AniyomiCore]) is a plain library with no Flutter types.
 */
object AniyomiEngineChannel {
    private const val CHANNEL = "dev.akash.skystream/aniyomi"
    private const val EVENTS = "dev.akash.skystream/aniyomi/events"

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val mainHandler = Handler(Looper.getMainLooper())

    fun register(messenger: BinaryMessenger, context: Context) {
        // Android's loader factory: the APK to PathClassLoader, dex built in.
        AniyomiCore.setLoaderFactory(AndroidExtensionLoaders)
        AniyomiCore.init(context)

        var sink: EventChannel.EventSink? = null
        EventChannel(messenger, EVENTS).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    sink = events
                }

                override fun onCancel(arguments: Any?) {
                    sink = null
                }
            },
        )
        AniyomiCore.setEventListener { event ->
            mainHandler.post {
                try {
                    sink?.success(event)
                } catch (_: Throwable) {
                    // Dart cancelled the stream mid-shutdown; nothing to do.
                }
            }
        }

        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any?>()
            val normalized = buildMap {
                for ((key, value) in args) if (key is String) put(key, value)
            }
            scope.launch {
                try {
                    val value = AniyomiCore.handle(call.method, normalized)
                    mainHandler.post { result.success(value) }
                } catch (error: Throwable) {
                    mainHandler.post {
                        result.error(
                            "aniyomi",
                            error.message ?: error.javaClass.simpleName,
                            null,
                        )
                    }
                }
            }
        }
    }
}
