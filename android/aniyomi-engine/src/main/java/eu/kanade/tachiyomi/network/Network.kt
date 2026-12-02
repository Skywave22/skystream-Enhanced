package eu.kanade.tachiyomi.network

import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.Headers
import okhttp3.HttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import rx.Observable
import rx.Subscriber
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit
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
            .cookieJar(SESSION_COOKIES)
            .followSslRedirects(true)
            .retryOnConnectionFailure(true)
            // Slow scrapers need longer than OkHttp's 10s defaults: a slow but
            // working site answered as a "timeout" on Home otherwise.
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .writeTimeout(30, TimeUnit.SECONDS)
            // Sites that gate on a browser user agent (Moflix's 403) get one,
            // unless the source set its own.
            .addInterceptor { chain ->
                val request = chain.request()
                val headed = if (request.header("User-Agent") == null) {
                    request.newBuilder()
                        .header("User-Agent", DEFAULT_USER_AGENT)
                        .build()
                } else {
                    request
                }
                val startedMs = System.currentTimeMillis()
                val response = chain.proceed(headed)
                // A trail of who was called and how they answered: the
                // extension swallows per-mirror failures, so an empty video
                // list would otherwise say nothing about the 403s underneath.
                HttpTrace.record(
                    headed.method + " " + headed.url.toString().take(160),
                    "HTTP " + response.code + " " +
                        (System.currentTimeMillis() - startedMs) + "ms",
                )
                response
            }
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

/**
 * The last few requests the shared client made, newest last: appended to
 * "no streams" errors so a screenshot shows which hosts the extension's
 * extractors actually hit and how they answered.
 */
object HttpTrace {
    private val ring = ArrayDeque<String>()

    @Synchronized
    fun record(request: String, result: String) {
        ring.addLast(result + " " + request)
        while (ring.size > 8) ring.removeFirst()
    }

    @Synchronized
    fun recent(): String = ring.joinToString(" ; ")
}

/**
 * Session cookies shared by every client derived from [NetworkHelper]'s:
 * a CloudFlare clearance picked up while fetching an OAuth token (AnimeOnsen)
 * or an embed page (AnimeStream's mirrors) must reach the next request, or
 * every follow-up is challenged into an empty list. Aniyomi's real stack
 * persists these through the WebView cookie manager; an in-process host
 * keeps them for the session instead.
 */
private val SESSION_COOKIES = object : CookieJar {
    private val store = ConcurrentHashMap<String, ConcurrentHashMap<String, Cookie>>()

    override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
        val now = System.currentTimeMillis()
        val host = store.getOrPut(url.host) { ConcurrentHashMap() }
        for (cookie in cookies) {
            if (cookie.expiresAt > now) host[cookie.name] = cookie else host.remove(cookie.name)
        }
    }

    override fun loadForRequest(url: HttpUrl): List<Cookie> =
        store[url.host]?.values?.filter { it.matches(url) }?.toList() ?: emptyList()
}

/** Builds a GET [Request]; the shape every source's `*Request` hook returns. */
fun GET(url: String, headers: Headers = Headers.Builder().build()): Request =
    Request.Builder().url(url).headers(headers).get().build()

/** Synchronous GET for call sites that consume the body immediately. */
fun OkHttpClient.get(url: String): Response {
    val request = Request.Builder().url(url).build()
    return newCall(request).execute()
}

// rx/await bridges (`asObservable`, `asObservableSuccess`, `awaitSuccess`)
// live in OkHttpExtensions.kt: extension APKs link against the
// `OkHttpExtensionsKt` facade by name, and duplicates here made every
// call site an overload-resolution ambiguity.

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
