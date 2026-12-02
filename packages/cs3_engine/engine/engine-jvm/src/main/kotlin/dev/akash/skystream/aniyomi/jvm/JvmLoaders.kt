package dev.akash.skystream.aniyomi.jvm

import dev.akash.cs3engine.jvm.Dex2Jar
import dev.akash.skystream.aniyomi.AniyomiCore
import java.io.File
import java.net.URLClassLoader

/**
 * The desktop half of the loader seam: an extension APK is DEX, which a JVM
 * cannot execute, so [Dex2Jar] (the same converter CloudStream's plugins go
 * through) turns it into a jar once, cached under the sidecar's data
 * directory, and the classes load child-first from there.
 */
object JvmLoaders : AniyomiCore.LoaderFactory {
    private var conversionCache: File = File(System.getProperty("java.io.tmpdir"), "aniyomi-converted")

    /** Where converted jars are cached; called once at sidecar start-up. */
    fun install(cacheRoot: File) {
        conversionCache = cacheRoot
        conversionCache.mkdirs()
    }

    override fun childFirst(packagePath: String, host: ClassLoader): AniyomiCore.ExtensionPackage =
        ChildFirstClassLoader(converted(File(packagePath)), packagePath, host)

    override fun parentFirst(packagePath: String, host: ClassLoader): AniyomiCore.ExtensionPackage =
        ParentFirstClassLoader(converted(File(packagePath)), packagePath, host)

    private fun converted(apk: File): File = Dex2Jar.convert(apk, conversionCache).jar
}

/** The host keeps these: an APK that shaded them would otherwise shadow the real ones. */
private val hostPrefixes = listOf(
    "java.", "javax.", "jdk.", "sun.",
    "android.", "androidx.", "com.android.", "dalvik.",
    "org.json.", "org.w3c.", "org.xml.",
    // APKs bundle kotlin-stdlib/kotlinx-coroutines, but the host's source-api
    // signatures (suspend functions take kotlin.coroutines.Continuation)
    // resolve them from the host: two copies = loader constraint violation
    // when linking an override (AnimeStream.getLatestUpdates died exactly
    // that way). One copy — the host's — is what Android's single runtime
    // namespace gives the same extension.
    "kotlin.", "kotlinx.",
)

/**
 * Child-first, mirroring Android's loader in AndroidExtensionLoaders.kt: the
 * extension's bundled dependencies win, everything the APK left `compileOnly`
 * (the source-api, okhttp, jsoup, rx…) falls through to the sidecar.
 */
private class ChildFirstClassLoader(
    classesJar: File,
    override val packagePath: String,
    private val host: ClassLoader,
) : URLClassLoader(arrayOf(classesJar.toURI().toURL()), host),
    AniyomiCore.ExtensionPackage {
    override val classLoader: ClassLoader get() = this

    override fun loadClass(name: String, resolve: Boolean): Class<*> {
        synchronized(this) {
            findLoadedClass(name)?.let { return it }
            if (hostPrefixes.any { name.startsWith(it) }) return host.loadClass(name)
            val local = try {
                findClass(name)
            } catch (_: ClassNotFoundException) {
                null
            }
            if (local != null) {
                if (resolve) resolveClass(local)
                return local
            }
            return host.loadClass(name)
        }
    }
}

/** Parent-first fallback when child-first linkage fails, as Aniyomi does. */
private class ParentFirstClassLoader(
    classesJar: File,
    override val packagePath: String,
    host: ClassLoader,
) : URLClassLoader(arrayOf(classesJar.toURI().toURL()), host),
    AniyomiCore.ExtensionPackage {
    override val classLoader: ClassLoader get() = this
}
