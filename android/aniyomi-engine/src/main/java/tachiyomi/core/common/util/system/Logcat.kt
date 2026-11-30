package tachiyomi.core.common.util.system

import android.util.Log
import logcat.LogPriority

/** Logs [message] under the given [priority]; the engine routes it to logcat. */
fun logcat(priority: LogPriority, throwable: Throwable? = null, message: () -> String) {
    val text = if (throwable != null) "${message()}: $throwable" else message()
    Log.println(priority.ordinal, "Aniyomi", text)
}
