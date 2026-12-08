package dev.akash.skystream.aniyomi

/**
 * Android's half of the loader seam: the APK goes straight to
 * `dalvik.system.PathClassLoader`, which reads the DEX inside it natively.
 *
 * Kept out of [AniyomiCore] so the same engine sources compile on the
 * desktop sidecar, where dex must be converted to a jar first.
 */
object AndroidExtensionLoaders : AniyomiCore.LoaderFactory {
    override fun childFirst(packagePath: String, host: ClassLoader): AniyomiCore.ExtensionPackage =
        ChildFirstClassLoader(packagePath, null, host)

    override fun parentFirst(packagePath: String, host: ClassLoader): AniyomiCore.ExtensionPackage =
        PathClassLoaderHolder(packagePath, null, host)
}

/**
 * Child-first loader: the extension's own classes win over the app's, so a
 * bundled dependency inside the APK shadows ours, while everything the APK
 * left `compileOnly` (the source-api, okhttp, jsoup, rx…) resolves from the
 * host. Mirrors Aniyomi's ChildFirstPathClassLoader.
 */
private class ChildFirstClassLoader(
    private val apkDexPath: String,
    librarySearchPath: String?,
    private val host: ClassLoader,
) : dalvik.system.PathClassLoader(apkDexPath, librarySearchPath, host),
    AniyomiCore.ExtensionPackage {
    override val classLoader: ClassLoader get() = this
    override val packagePath: String get() = apkDexPath

    override fun loadClass(name: String, resolve: Boolean): Class<*> {
        // Android's public SDK stubs omit getClassLoadingLock, so the
        // loader itself is the monitor; loads through one loader are
        // rare enough that the coarser lock costs nothing.
        synchronized(this) {
            findLoadedClass(name)?.let { return it }
            // Framework and boot types are the host's, always: an APK that
            // shaded a copy of androidx would otherwise shadow the real one.
            // Everything else is child-first with a parent fallback, so a
            // bundled extractor under eu.kanade.tachiyomi.lib wins while
            // the compileOnly source-api, okhttp, jsoup… fall through.
            if (name.startsWith("java.") ||
                name.startsWith("javax.") ||
                name.startsWith("jdk.") ||
                name.startsWith("sun.") ||
                name.startsWith("android.") ||
                name.startsWith("androidx.") ||
                name.startsWith("com.android.") ||
                name.startsWith("dalvik.") ||
                name.startsWith("org.json.") ||
                name.startsWith("org.w3c.") ||
                name.startsWith("org.xml.")
            ) {
                return host.loadClass(name)
            }
            val local = try {
                // The inherited BaseDexClassLoader.findClass is the raw
                // dex lookup with no parent delegation, and it DEFINES
                // the class with THIS loader as the defining loader.
                // That matters: verification resolves a class's
                // superclass and interfaces through its defining loader,
                // so they must come back through this child-first
                // loadClass. The previous design defined classes via an
                // inner PathClassLoader, making that inner — a plain
                // parent-first loader — the definer; the extension's
                // R8-short superclass chain (a1 → s → t) was then
                // resolved against the host, hit the host's own final
                // `a1`, and failed with "Superclass a1 … is declared
                // final" before anything could load.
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

    override fun close() {
        // PathClassLoader has no close() before API 26's DexClassLoader;
        // the loader is dropped with its jar either way.
    }
}

/** Parent-first fallback when child-first linkage fails, as Aniyomi does. */
private class PathClassLoaderHolder(
    override val packagePath: String,
    librarySearchPath: String?,
    host: ClassLoader,
) : dalvik.system.PathClassLoader(packagePath, librarySearchPath, host),
    AniyomiCore.ExtensionPackage {
    override val classLoader: ClassLoader get() = this

    override fun close() {
        // PathClassLoader has no close before API 26's DexClassLoader;
        // the loader is dropped with its jar either way.
    }
}
