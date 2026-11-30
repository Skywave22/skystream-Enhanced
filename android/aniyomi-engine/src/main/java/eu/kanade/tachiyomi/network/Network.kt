package eu.kanade.tachiyomi.network

import okhttp3.Call
import okhttp3.Headers
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import rx.Observable
import rx.Subscriber
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.suspendCancellableCoroutine

/**
 * The network stack AnimeHttpSource delegates to: one shared OkHttp client and
 * the user agent every source request carries. The real Aniyomi class pulls
 * these from the app's DI graph and WebView cookie jar; a single plain client
 * is what an in-process extension host needs.
 */
class NetworkHelper {
    val client: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .followRedirects(true)
            .followSslRedirects(true)
            .retryOnConnectionFailure(true)
            .build()
    }

    fun defaultUserAgentProvider(): String = DEFAULT_USER_AGENT

    companion object {
        // The UA Android's WebView reports on current devices; sites that gate
        // on it accept this where a bare OkHttp string is turned away.
        const val DEFAULT_USER_AGENT =
            "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 " +
                "(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36"
    }
}

/** Builds a GET [Request]; the shape every source's `*Request` hook returns. */
fun GET(url: String, headers: Headers = Headers.Builder().build()): Request =
    Request.Builder().url(url).headers(headers).get().build()

/** Synchronous GET for call sites that consume the body immediately. */
fun OkHttpClient.get(url: String): Response {
    val request = Request.Builder().url(url).build()
    return newCall(request).execute()
}

/** rx bridge: emits the successful response, errors on a non-2xx. */
fun Call.asObservable(): Observable<Response> = Observable.create { subscriber ->
    val callback = object : okhttp3.Callback {
        override fun onFailure(call: Call, e: java.io.IOException) {
            if (!subscriber.isUnsubscribed) subscriber.onError(e)
        }

        override fun onResponse(call: Call, response: Response) {
            if (!subscriber.isUnsubscribed) {
                subscriber.onNext(response)
                subscriber.onCompleted()
            }
        }
    }
    enqueue(callback)
    subscriber.add(rx.subscriptions.Subscriptions.create { cancel() })
}

/** rx bridge used by every `fetch*` method: success response or error. */
fun Call.asObservableSuccess(): Observable<Response> = asObservable().map { response ->
    if (!response.isSuccessful) response.close().let {
        throw eu.kanade.tachiyomi.network.HttpException(response)
    }
    response
}

/** suspend bridge used by the hoster/video chain. */
suspend fun Call.awaitSuccess(): Response = suspendCancellableCoroutine { continuation ->
    val callback = object : okhttp3.Callback {
        override fun onFailure(call: Call, e: java.io.IOException) {
            if (continuation.isActive) continuation.resumeWithException(e)
        }

        override fun onResponse(call: Call, response: Response) {
            if (!continuation.isActive) {
                response.close()
                return
            }
            if (!response.isSuccessful) {
                response.close()
                continuation.resumeWithException(eu.kanade.tachiyomi.network.HttpException(response))
            } else {
                continuation.resume(response)
            }
        }
    }
    enqueue(callback)
    continuation.invokeOnCancellation { cancel() }
}

/** Mirrors Aniyomi's exception for non-2xx responses, carrying the code. */
class HttpException(val response: Response) : Exception(
    "HTTP ${response.code} ${response.message} for ${response.request.url}",
) {
    val code: Int get() = response.code
}

/**
 * suspend single-value await over an rx1 Observable: the bridge
 * `AnimeCatalogueSource` uses to run the legacy `fetch*` methods.
 */
suspend fun <T> rx.Observable<T>.awaitSingleOnce(): T = suspendCancellableCoroutine { continuation ->
    var delivered = false
    val subscriber = object : Subscriber<T>() {
        private var value: T? = null
        private var hasValue = false

        override fun onNext(t: T) {
            value = t
            hasValue = true
        }

        override fun onError(e: Throwable) {
            if (!delivered && continuation.isActive) {
                delivered = true
                continuation.resumeWithException(e)
            }
        }

        override fun onCompleted() {
            if (delivered || !continuation.isActive) return
            delivered = true
            if (hasValue) {
                @Suppress("UNCHECKED_CAST")
                continuation.resume(value as T)
            } else {
                continuation.resumeWithException(NoSuchElementException("The Observable completed empty"))
            }
        }
    }
    subscribe(subscriber)
    continuation.invokeOnCancellation { subscriber.unsubscribe() }
}
