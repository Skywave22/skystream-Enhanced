package dev.akash.skystream.aniyomi

import android.app.Application
import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.preference.DialogPreference
import androidx.preference.EditTextPreference
import androidx.preference.ListPreference
import androidx.preference.MultiSelectListPreference
import androidx.preference.Preference
import androidx.preference.PreferenceGroup
import androidx.preference.PreferenceManager
import androidx.preference.PreferenceScreen
import androidx.preference.TwoStatePreference
import eu.kanade.tachiyomi.animesource.AnimeSource
import eu.kanade.tachiyomi.animesource.AnimeSourceFactory
import eu.kanade.tachiyomi.animesource.ConfigurableAnimeSource
import eu.kanade.tachiyomi.animesource.model.AnimeFilter
import eu.kanade.tachiyomi.animesource.model.AnimeFilterList
import eu.kanade.tachiyomi.animesource.model.AnimesPage
import eu.kanade.tachiyomi.animesource.model.Hoster
import eu.kanade.tachiyomi.animesource.model.SAnime
import eu.kanade.tachiyomi.animesource.model.SEpisode
import eu.kanade.tachiyomi.animesource.model.Video
import eu.kanade.tachiyomi.animesource.online.AnimeHttpSource
import eu.kanade.tachiyomi.network.HttpTrace
import eu.kanade.tachiyomi.network.NetworkHelper
import kotlinx.serialization.json.Json
import kotlinx.serialization.protobuf.ProtoBuf
import java.io.File
import java.io.IOException
import java.lang.reflect.InvocationTargetException
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLConnection
import java.security.MessageDigest
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicInteger
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import uy.kohesive.injekt.Injekt
import uy.kohesive.injekt.api.addSingleton
import uy.kohesive.injekt.api.addSingletonFactory
import uy.kohesive.injekt.api.hasFactory

/**
 * The in-process JVM engine behind `dev.akash.skystream/aniyomi`.
 *
 * Dart hands us an Aniyomi extension package (an APK carrying `classes.dex`,
 * installed from an Aniyomi index); this loads it with a child-first
 * classloader over the vendored extensions source-api, then answers the
 * provider protocol: list its sources, search, home, details, episodes and
 * stream links — the calls `AniyomiRepository` makes over the MethodChannel.
 *
 * Events flow back over the paired EventChannel (`jarLoaded`,
 * `providersListed`, `download*`), which is how the repository learns what a
 * jar registers before its first provider is used.
 */
object AniyomiCore {
    private const val TAG = "AniyomiEngine"
    private const val CHANNEL_NAME = "dev.akash.skystream/aniyomi"
    private const val EVENTS_NAME = "dev.akash.skystream/aniyomi/events"

    // Manifest keys an Aniyomi extension declares (AnimeExtensionLoader).
    private const val META_SOURCE_CLASS = "tachiyomi.animeextension.class"
    private const val META_NAME = "aniyomix.name"
    private const val META_EXTENSION_LIB = "aniyomix.extensionLib"

    private val loadMutex = Mutex()
    private val nextChannelId = AtomicInteger(1)

    private var appContext: Context? = null

    /** One loaded package, keyed by the URL Dart installed it from. */
    private class LoadedJar(
        val channelId: Int,
        val jarUrl: String,
        val sources: List<AnimeSource>,
        val loader: ExtensionPackage,
        /** Parent-first retries a child-first LinkageError fell back to:
         *  they must stay open while the sources run and close on unload. */
        val extraLoaders: List<ExtensionPackage> = emptyList(),
    )

    private val jars = ConcurrentHashMap<String, LoadedJar>()

    /**
     * Titles seen on list items, keyed by the url they came with. A details
     * parse that leaves the lateinit `title` unset (a page the selector did
     * not recognise) still shows the name the list knew the item by instead
     * of failing the whole screen.
     */
    private val recentTitles = ConcurrentHashMap<String, String>()
    private val byChannel = ConcurrentHashMap<Int, LoadedJar>()

    /** Longest-prefix index so a details/streams URL finds its source. */
    @Volatile
    private var urlIndex: List<Pair<String, AnimeSource>> = emptyList()

    /** The app-side channel forwards events here before Dart sees them. */
    @Volatile
    private var listener: ((Map<String, Any?>) -> Unit)? = null

    fun setEventListener(listener: ((Map<String, Any?>) -> Unit)?) {
        this.listener = listener
    }

    /** Prepares the host context; called once when the channel registers. */
    fun init(context: Context) {
        val application = context.applicationContext
        appContext = application
        AniyomiEnv.install(application as android.app.Application)
    }

    /**
     * Runs one MethodChannel call. The glue owns the coroutine scope and the
     * reply; nothing below crosses a Flutter type, so the engine stays a
     * plain library.
     */
    suspend fun handle(method: String, args: Map<String, Any?>): Any? {
        val ctx = appContext ?: throw IllegalStateException("engine is not registered")
        return when (method) {
            "loadJar" -> {
                val jarUrl = args["jarUrl"] as? String
                    ?: throw IllegalArgumentException("loadJar needs jarUrl")
                loadJar(ctx, jarUrl)
            }

            "listProviders" -> {
                val jarUrl = args["jarUrl"] as? String
                    ?: throw IllegalArgumentException("listProviders needs jarUrl")
                providerMaps(requireJar(jarUrl))
            }

            "uiAction" -> {
                // Dart addresses the jar through `session`: the repository
                // passes the loadJar channel id there.
                val session = (args["session"] as? Number)?.toInt()
                    ?: throw IllegalArgumentException("uiAction needs a session")
                val node = (args["node"] as? Number)?.toInt() ?: 0
                val action = args["action"] as? String
                    ?: throw IllegalArgumentException("uiAction needs an action")
                // channelId rides in session; pass it as both ids.
                uiAction(
                    session,
                    session,
                    node,
                    action,
                    args["value"],
                    args["sourceName"] as? String,
                    args["sourceLang"] as? String,
                )
            }

            "download" -> {
                val jarUrl = args["jarUrl"] as? String
                    ?: throw IllegalArgumentException("download needs jarUrl")
                @Suppress("UNCHECKED_CAST")
                val item = args["item"] as? Map<String, Any?> ?: emptyMap()
                downloadPackage(ctx, jarUrl, item)
                null
            }

            "unloadJar" -> {
                val jarUrl = args["jarUrl"] as? String ?: ""
                // Under the load lock: a load of the same URL must not read
                // the package while it is being forgotten.
                loadMutex.withLock {
                    jars.remove(jarUrl)?.let { jar ->
                        byChannel.remove(jar.channelId)
                        preferenceScreens.remove(jar.channelId)
                        rebuildUrlIndex()
                        jar.extraLoaders.forEach { runCatching { it.close() } }
                        jar.loader.close()
                    }
                    // An update is served from the same URL more often than
                    // not: the cached package (and ART's compiled copy) must
                    // go, or the next load opens the old version again.
                    if (args["forget"] == true && jarUrl.isNotEmpty()) {
                        forgetPackage(ctx, jarUrl)
                    }
                }
                null
            }

            "dispose" -> {
                jars.values.forEach { jar ->
                    jar.extraLoaders.forEach { runCatching { it.close() } }
                    runCatching { jar.loader.close() }
                }
                jars.clear()
                byChannel.clear()
                urlIndex = emptyList()
                null
            }

            // The extension-UI verbs belong to sources that draw their own
            // screens; anime sources never do.
            "openSource", "closeUi", "typeText", "navigate" -> null

            else -> throw IllegalArgumentException("unimplemented method '$method'")
        }
    }

    // -- loading -----------------------------------------------------------

    private fun requireJar(jarUrl: String): LoadedJar =
        jars[jarUrl] ?: throw IllegalStateException("no extension loaded for $jarUrl")

    private suspend fun loadJar(context: Context, jarUrl: String): Int {
        jars[jarUrl]?.let { return it.channelId }
        return loadMutex.withLock {
            jars[jarUrl]?.let { return@withLock it.channelId }
            val file = fetchPackage(context, jarUrl)
            val manifest = readManifest(context, file)
            val sourceClasses = manifest.sourceClasses
            if (sourceClasses.isEmpty()) {
                throw IllegalStateException(
                    "${manifest.label} declares no ${META_SOURCE_CLASS} metadata",
                )
            }
            manifest.libVersion?.let { lib ->
                if (lib < MIN_LIB_VERSION) {
                    Log.w(TAG, "${manifest.label} targets extensions-lib $lib; loading anyway")
                }
            }

            val loader = newChildFirst(file.absolutePath, context.classLoader)
            // Multisrc themes (AnimeStream and friends) build their
            // SharedPreferences in the constructor via Injekt.get<Application>();
            // extensions-lib compiles that against the app's Injekt graph, so
            // the host must provide the same singletons Aniyomi registers.
            if (!Injekt.hasFactory<Application>()) {
                Injekt.addSingleton<Application>(context.applicationContext as Application)
            }
            if (!Injekt.hasFactory<NetworkHelper>()) {
                Injekt.addSingleton<NetworkHelper>(NetworkHelper())
            }
            // Aniyomi's AppModule registers these for extensions that
            // `Injekt.get()` them (AniZone's JSON parsing died without Json).
            if (!Injekt.hasFactory<Json>()) {
                Injekt.addSingletonFactory {
                    Json {
                        ignoreUnknownKeys = true
                        explicitNulls = false
                    }
                }
            }
            if (!Injekt.hasFactory<ProtoBuf>()) {
                Injekt.addSingletonFactory<ProtoBuf> { ProtoBuf }
            }
            val fallbacks = mutableListOf<ExtensionPackage>()
            val sources = sourceClasses.flatMap { className ->
                instantiate(className, loader, fallbacks)
            }
                .filterIsInstance<AnimeSource>()
            if (sources.isEmpty()) {
                throw IllegalStateException("${manifest.label} provides no anime sources")
            }

            val jar = LoadedJar(
                channelId = nextChannelId.getAndIncrement(),
                jarUrl = jarUrl,
                sources = sources,
                loader = loader,
                extraLoaders = fallbacks,
            )
            jars[jarUrl] = jar
            byChannel[jar.channelId] = jar
            rebuildUrlIndex()

            val providers = providerMaps(jar)
            emit(
                mapOf(
                    "event" to "jarLoaded",
                    "channelId" to jar.channelId,
                    "jarUrl" to jarUrl,
                ),
            )
            emit(
                mapOf(
                    "event" to "providersListed",
                    "channelId" to jar.channelId,
                    "providers" to providers,
                ),
            )
            Log.i(TAG, "loaded ${manifest.label}: ${sources.size} source(s) on channel ${jar.channelId}")
            jar.channelId
        }
    }

    private class ManifestInfo(
        val label: String,
        val sourceClasses: List<String>,
        val libVersion: Double?,
    )

    private fun readManifest(context: Context, file: File): ManifestInfo {
        val info = context.packageManager.getPackageArchiveInfo(
            file.absolutePath,
            PackageManager.GET_META_DATA,
        ) ?: throw IllegalStateException("not an installable package: ${file.name}")
        val appInfo = info.applicationInfo ?: throw IllegalStateException("no application info")
        // API 33+ leaves sourceDir unset for archives; assets need it fixed up.
        if (appInfo.sourceDir.isNullOrEmpty()) appInfo.sourceDir = file.absolutePath
        if (appInfo.publicSourceDir.isNullOrEmpty()) appInfo.publicSourceDir = file.absolutePath

        val metaData = appInfo.metaData
        val rawClasses = metaData?.getString(META_SOURCE_CLASS)
            ?: throw IllegalStateException("missing $META_SOURCE_CLASS")
        val packageName = info.packageName ?: ""
        val classes = rawClasses.split(';')
            .map { it.trim() }
            .filter { it.isNotEmpty() }
            .map { if (it.startsWith(".")) packageName + it else it }

        val label = metaData.getString(META_NAME)
            ?: context.packageManager.getApplicationLabel(appInfo).toString()
                .substringAfter("Aniyomi: ")
        val lib = metaData.getInt(META_EXTENSION_LIB, 0).takeIf { it > 0 }?.toDouble()
            ?: info.versionName?.substringBeforeLast('.')?.toDoubleOrNull()
        return ManifestInfo(label, classes, lib)
    }

    private fun instantiate(
        className: String,
        loader: ExtensionPackage,
        fallbacks: MutableList<ExtensionPackage>,
    ): List<Any> {
        val instance = try {
            Class.forName(className, false, loader.classLoader).getDeclaredConstructor().newInstance()
        } catch (first: Throwable) {
            // Reflection wraps whatever the constructor threw, so the raw
            // error reads only "InvocationTargetException"; unwrap so Error
            // Details shows the real cause (a missing class, a failed check…).
            val cause = when (first) {
                is InvocationTargetException -> first.cause ?: first
                is ExceptionInInitializerError -> first.cause ?: first
                else -> first
            }
            if (cause is ClassNotFoundException) throw cause
            if (cause !is LinkageError && cause !is RuntimeException && cause !is Exception) {
                throw first // an Error we shouldn't reinterpret (OOM…): keep it
            }
            if (cause !is LinkageError) {
                throw IllegalStateException("$className constructor threw: $cause", cause)
            }
            // Child-first broke a shared type: parent-first, as Aniyomi does.
            Log.w(TAG, "child-first load failed for $className, retrying parent-first", cause)
            val fallback = newParentFirst(loader.packagePath, appContext!!.classLoader)
            // Keep it: the instance's classes live in this loader, and a
            // closed URLClassLoader cannot resolve anything it has not yet
            // loaded (AnimeStreamFilters died exactly that way — CNFE from a
            // jar that contained the class). Closed on unloadJar/dispose.
            fallbacks += fallback
            try {
                Class.forName(className, false, fallback.classLoader).getDeclaredConstructor().newInstance()
            } catch (second: Throwable) {
                val secondCause = when (second) {
                    is InvocationTargetException -> second.cause ?: second
                    is ExceptionInInitializerError -> second.cause ?: second
                    else -> second
                }
                // Keep the child-first cause: on a minified host the
                // parent-first retry can fail differently (R8 short names
                // collide with the host's), and only the first error
                // explains the root cause.
                throw IllegalStateException(
                    "$className failed child-first and parent-first: " +
                        "child-first=$cause; parent-first=$secondCause",
                    secondCause,
                )
            }
        }
        return when (instance) {
            is AnimeSource -> listOf(instance)
            is AnimeSourceFactory -> instance.createSources()
            else -> throw IllegalStateException(
                "$className is neither an AnimeSource nor an AnimeSourceFactory",
            )
        }
    }

    private suspend fun providerMaps(jar: LoadedJar): List<Map<String, Any?>> {
        // Built where Aniyomi builds a source's screen: on the main thread.
        val settings = onMainThread { jar.sources.map(::declaresSettings) }
        return jar.sources.mapIndexed { index, source ->
            mapOf(
                "name" to source.name,
                "mainUrl" to (source as? AnimeHttpSource)?.baseUrl.orEmpty(),
                "lang" to source.lang,
                "types" to listOf("ANIME"),
                "hasMainPage" to true,
                "sections" to homeSections(source),
                "hasSettings" to settings[index],
            )
        }
    }

    /**
     * Whether the tile should offer a Settings gear: the source declares its
     * own screen *and* it has a field to show. Plenty of extensions implement
     * [ConfigurableAnimeSource] with an empty `setupPreferenceScreen` — a gear
     * that opens an empty dialog is noise, so the probe builds the screen once
     * and asks whether anything is on it.
     */
    private fun declaresSettings(source: AnimeSource): Boolean {
        if (source !is ConfigurableAnimeSource) return false
        return try {
            val context = AniyomiEnv.requireApplication()
            val manager = PreferenceManager(context)
            manager.setSharedPreferencesName("source_${source.id}")
            val screen = manager.createPreferenceScreen(context)
            source.setupPreferenceScreen(screen)
            preferenceMaps(screen).any { it["type"] != "category" }
        } catch (error: Throwable) {
            // A screen that will not build is not a screen to offer.
            Log.w(TAG, "settings probe failed for ${source.name}", error)
            false
        }
    }

    private fun homeSections(source: AnimeSource): List<String> {
        val sections = mutableListOf("Popular")
        if (source.supportsLatest) sections += "Latest"
        sections += genreSectionNames(source).take(5)
        return sections
    }

    /**
     * Rows past Popular/Latest, from the extension's own filter groups: the
     * ones that read as genres ("Genres", "Gêneros", …) contribute their
     * first few check boxes as sections — "Action", "Comedy" — the way a
     * CloudStream main page lists them.
     */
    private fun genreSectionNames(source: AnimeSource): List<String> {
        val filters = try {
            source.getFilterList()
        } catch (error: Throwable) {
            Log.w(TAG, "filters unreadable for ${source.name}", error)
            return emptyList()
        }
        val names = filters.list
            .filterIsInstance<AnimeFilter.Group<*>>()
            .filter { it.name.contains("genr", ignoreCase = true) }
            .flatMap { group -> group.state.filterIsInstance<AnimeFilter.CheckBox>() }
            .map { it.name }
            .filter { name ->
                name.isNotBlank() &&
                    !name.equals("Popular", ignoreCase = true) &&
                    !name.equals("Latest", ignoreCase = true)
            }
            .distinct()
        Log.d(TAG, "filters for ${source.name}: ${filters.list.map { it.name }} -> sections $names")
        return names
    }

    private fun rebuildUrlIndex() {
        urlIndex = jars.values
            .flatMap { it.sources }
            .filterIsInstance<AnimeHttpSource>()
            .map { it.baseUrl.trimEnd('/') to it as AnimeSource }
            .sortedByDescending { it.first.length }
    }

    // -- the provider protocol ---------------------------------------------

    private suspend fun uiAction(
        channelId: Int,
        session: Int,
        node: Int,
        action: String,
        value: Any?,
        sourceName: String? = null,
        sourceLang: String? = null,
    ): Map<String, Any?> {
        val jar = byChannel[channelId]
            ?: throw IllegalStateException("unknown channel $channelId")
        // Settings address one configurable source of the jar: the one Dart
        // names (a multi-language jar keeps a prefs file per source), else
        // the first.
        // Aniyomi builds a source's screen and runs its change listeners on
        // the main thread; extensions rely on that (a listener's Toast -
        // "restart the app", "not a valid URL" - needs a Looper), so the
        // settings run there too, not on this IO thread.
        if (action == "preferences") {
            val source = settingsSource(jar, sourceName, sourceLang)
            return onMainThread { preferencesResponse(jar, source) }
        }
        if (action == "setPreference") {
            val source = settingsSource(jar, sourceName, sourceLang)
            return onMainThread { setPreferenceResponse(jar, source, value) }
        }
        val source = resolveSource(jar, action, value, sourceName, sourceLang)
        return when (action) {
            "search" -> {
                val query = value as? String ?: ""
                val page = source.searchPage(query)
                mapOf("items" to page.animes.map { it.toItemMap() })
            }

            "home" -> homeResponse(source, value as? String)
            "homePage" -> homePageResponse(source, value)
            "details" -> detailsResponse(source, value as? String ?: "")
            "loadStreams" -> streamsResponse(source, value as? String ?: "")
            // Screens with a UI surface are not implemented; report closed
            // rather than hang a caller waiting for a window.
            "screen" -> mapOf("closed" to true)
            else -> throw IllegalArgumentException("unknown uiAction '$action'")
        }.also {
            Log.d(TAG, "uiAction $action (session=$session node=$node) -> ${it.keys}")
        }
    }

    private val mainHandler by lazy { Handler(Looper.getMainLooper()) }

    /** Runs [block] on the main thread and waits for it. */
    private suspend fun <T> onMainThread(block: () -> T): T {
        if (Looper.myLooper() == Looper.getMainLooper()) return block()
        return suspendCancellableCoroutine { continuation ->
            mainHandler.post {
                if (!continuation.isActive) return@post
                try {
                    continuation.resume(block())
                } catch (error: Throwable) {
                    continuation.resumeWithException(error)
                }
            }
        }
    }

    /**
     * Live preference screens, by channel and then source id: reopened on
     * each read, held for writes.
     */
    private val preferenceScreens = ConcurrentHashMap<Int, ConcurrentHashMap<Long, PreferenceScreen>>()

    /** The configurable source [sourceName]/[sourceLang] names, else the jar's first. */
    private fun settingsSource(
        jar: LoadedJar,
        sourceName: String?,
        sourceLang: String?,
    ): ConfigurableAnimeSource? {
        val configurable = jar.sources.filterIsInstance<ConfigurableAnimeSource>()
        if (sourceName != null) {
            configurable.firstOrNull {
                it.name == sourceName && (sourceLang.isNullOrEmpty() || it.lang == sourceLang)
            }?.let { return it }
            configurable.firstOrNull { it.name == sourceName }?.let { return it }
        }
        return configurable.firstOrNull()
    }

    /**
     * The extension's own settings, declared through
     * [ConfigurableAnimeSource.setupPreferenceScreen] and read back from the
     * same [SharedPreferences] file the source reads at runtime
     * (`source_<id>`), serialized for the Dart settings dialog.
     */
    private fun preferencesResponse(
        jar: LoadedJar,
        source: ConfigurableAnimeSource?,
    ): Map<String, Any?> {
        if (source == null) return mapOf("preferences" to emptyList<Map<String, Any?>>())
        val context = AniyomiEnv.requireApplication()
        val manager = PreferenceManager(context)
        manager.setSharedPreferencesName("source_${source.id}")
        val screen = manager.createPreferenceScreen(context)
        try {
            source.setupPreferenceScreen(screen)
        } catch (error: Throwable) {
            Log.w(TAG, "preference screen failed for ${source.name}", error)
            throw IllegalStateException(
                "Could not open ${source.name} settings: ${describeError(error)}",
            )
        }
        preferenceScreens.getOrPut(jar.channelId) { ConcurrentHashMap() }[source.id] = screen
        return mapOf("preferences" to preferenceMaps(screen))
    }

    /** Applies one written value through the preference's own change pipeline. */
    private fun setPreferenceResponse(
        jar: LoadedJar,
        source: ConfigurableAnimeSource?,
        value: Any?,
    ): Map<String, Any?> {
        @Suppress("UNCHECKED_CAST")
        val args = value as? Map<String, Any?>
            ?: throw IllegalArgumentException("setPreference needs a map")
        val key = args["key"] as? String
            ?: throw IllegalArgumentException("setPreference needs a key")
        source ?: throw IllegalStateException("settings are unavailable for this extension")
        if (preferenceScreens[jar.channelId]?.get(source.id) == null) preferencesResponse(jar, source)
        val screen = preferenceScreens[jar.channelId]?.get(source.id)
            ?: throw IllegalStateException("settings are unavailable for this extension")
        val pref = findPreference(screen, key)
            ?: throw IllegalArgumentException("unknown setting '$key'")
        val raw = args["value"]
        val accepted = when (pref) {
            is EditTextPreference -> {
                val next = raw?.toString().orEmpty()
                pref.callChangeListener(next).also { if (it) pref.text = next }
            }
            is ListPreference -> {
                val next = raw?.toString().orEmpty()
                pref.callChangeListener(next).also { if (it) pref.value = next }
            }
            is MultiSelectListPreference -> {
                val next = (raw as? List<*>)?.map { it.toString() }?.toSet() ?: emptySet()
                pref.callChangeListener(next).also { if (it) pref.values = next }
            }
            // SwitchPreferenceCompat, SwitchPreference and CheckBoxPreference.
            is TwoStatePreference -> {
                val next = raw as? Boolean ?: raw?.toString().toBoolean()
                pref.callChangeListener(next).also { if (it) pref.isChecked = next }
            }
            else -> false
        }
        return mapOf(
            "ok" to accepted,
            "preferences" to preferenceMaps(screen),
        )
    }

    private fun preferenceMaps(group: PreferenceGroup): List<Map<String, Any?>> {
        val out = mutableListOf<Map<String, Any?>>()
        for (i in 0 until group.preferenceCount) {
            val pref = group.getPreference(i)
            // What the source hides, the screen does not show.
            if (!pref.isVisible) continue
            if (pref is PreferenceGroup) {
                if (pref.preferenceCount == 0) continue
                out += mapOf(
                    "type" to "category",
                    "key" to pref.key,
                    "title" to pref.title?.toString().orEmpty(),
                )
                out += preferenceMaps(pref)
            } else {
                out += preferenceMap(pref)
            }
        }
        return out
    }

    private fun preferenceMap(pref: Preference): Map<String, Any?> {
        val base = mutableMapOf<String, Any?>(
            "key" to pref.key,
            "title" to pref.title?.toString().orEmpty(),
            "enabled" to pref.isEnabled,
        )
        if (pref is DialogPreference) {
            // Aniyomi titles a dialog with the preference's own title when
            // the source gave it none; the message is the source's help
            // text (what to type, what happens after).
            base["dialogTitle"] = pref.dialogTitle?.toString()?.takeIf { it.isNotEmpty() }
                ?: pref.title?.toString().orEmpty()
            base["dialogMessage"] = pref.dialogMessage?.toString().orEmpty()
        }
        when (pref) {
            is EditTextPreference -> {
                base["type"] = "editText"
                base["value"] = pref.text.orEmpty()
                base["summary"] = pref.summary?.toString().orEmpty()
            }
            is ListPreference -> {
                base["type"] = "list"
                base["value"] = pref.value
                base["entries"] = preferenceEntries(pref.entries, pref.entryValues)
                base["summary"] = resolvedSummary(pref.summary, pref.entry)
            }
            is MultiSelectListPreference -> {
                base["type"] = "multiSelect"
                base["value"] = pref.values?.toList().orEmpty()
                base["entries"] = preferenceEntries(pref.entries, pref.entryValues)
                base["summary"] = pref.summary?.toString().orEmpty()
            }
            is TwoStatePreference -> {
                base["type"] = "switch"
                base["value"] = pref.isChecked
                // A two-state preference may say what each state means.
                base["summary"] = (
                    if (pref.isChecked) pref.summaryOn else pref.summaryOff
                    )?.toString()?.takeIf { it.isNotEmpty() }
                    ?: pref.summary?.toString().orEmpty()
            }
            else -> {
                base["type"] = "plain"
                base["summary"] = pref.summary?.toString().orEmpty()
            }
        }
        return base
    }

    private fun preferenceEntries(
        entries: Array<out CharSequence>?,
        values: Array<out CharSequence>?,
    ): List<Map<String, Any?>> {
        if (entries == null) return emptyList()
        return entries.mapIndexed { index, entry ->
            mapOf(
                "title" to entry.toString(),
                "value" to (values?.getOrNull(index)?.toString() ?: entry.toString()),
            )
        }
    }

    /** A `%s` summary shows the current choice, the way the preference would. */
    private fun resolvedSummary(summary: CharSequence?, current: CharSequence?): String {
        val text = summary?.toString().orEmpty()
        return if (text.contains("%s")) text.replace("%s", current?.toString().orEmpty()) else text
    }

    private fun findPreference(group: PreferenceGroup, key: String): Preference? {
        for (i in 0 until group.preferenceCount) {
            val pref = group.getPreference(i)
            if (pref.key == key) return pref
            if (pref is PreferenceGroup) findPreference(pref, key)?.let { return it }
        }
        return null
    }

    private fun resolveSource(
        jar: LoadedJar,
        action: String,
        value: Any?,
        sourceName: String? = null,
        sourceLang: String? = null,
    ): AnimeSource {
        // Dart names the provider's own source: the right language variant of
        // a multi-source jar, instead of whatever the jar lists first.
        if (sourceName != null) {
            jar.sources.firstOrNull {
                it.name == sourceName &&
                    (sourceLang.isNullOrEmpty() || it.lang == sourceLang)
            }?.let { return it }
            jar.sources.firstOrNull { it.name == sourceName }?.let { return it }
        }
        if ((action == "details" || action == "loadStreams") && value is String) {
            val match = urlIndex.firstOrNull { value.startsWith(it.first) }
            if (match != null && jar.sources.contains(match.second)) return match.second
            // Same jar, different host spelling: fall back to any of its sources.
            jar.sources.filterIsInstance<AnimeHttpSource>().firstOrNull {
                value.startsWith(it.baseUrl.trimEnd('/'))
            }?.let { return it }
            // A relative or rewritten URL: same host as the source's own base
            // still names it (multi-source jars otherwise get the wrong one).
            val host = runCatching { Uri.parse(value).host }.getOrNull()
            if (host != null) {
                jar.sources.filterIsInstance<AnimeHttpSource>().firstOrNull {
                    runCatching { Uri.parse(it.baseUrl).host }.getOrNull() == host
                }?.let { return it }
            }
        }
        // A jar from an Aniyomi index is normally one source; multi-source
        // factories answer from their first source until Dart names one.
        return jar.sources.first()
    }

    private fun AnimeSource.searchPage(query: String): AnimesPage =
        runBlockingCompat { getSearchAnime(1, query, AnimeFilterList()) }

    private suspend fun homeResponse(source: AnimeSource, section: String?): Map<String, Any?> {
        val wanted = section?.trim().orEmpty()
        if (wanted.isNotEmpty() &&
            !wanted.contains("popular", ignoreCase = true) &&
            !wanted.contains("latest", ignoreCase = true)
        ) {
            // A genre row: one filtered first page through the extension's own
            // search path, failing alone if the filter is not there.
            return mapOf(
                "sections" to listOf(
                    homeSection(source, wanted) {
                        runBlockingCompat { genrePage(source, wanted) }
                    },
                ),
                // Warm by now (a page has been fetched), so this names the
                // genre rows the descriptor could not know yet.
                "names" to homeSections(source),
            )
        }
        val wantsPopular = wanted.isEmpty() || wanted.contains("popular", ignoreCase = true)
        val wantsLatest = wanted.isEmpty() || wanted.contains("latest", ignoreCase = true)
        val fetchPopular = wantsPopular || !wantsLatest
        val fetchLatest = wantsLatest && source.supportsLatest
        // Popular and Latest are two independent pages: fetched together, or a
        // slow network pays both round trips back to back and home takes twice
        // as long to show anything.
        if (fetchPopular && fetchLatest) {
            return coroutineScope {
                val popular = async(Dispatchers.IO) {
                    runCatching { source.getPopularAnime(1) }
                }
                val latest = async(Dispatchers.IO) {
                    runCatching { source.getLatestUpdates(1) }
                }
                mapOf(
                    "sections" to listOf(
                        homeSectionResult(source, "Popular", popular.await()),
                        homeSectionResult(source, "Latest", latest.await()),
                    ),
                    // After the fetches the extension's filter list is built
                    // (AnimeStream-family builds it on the first page), so the
                    // response names every row it can now serve - genre rows
                    // the cold descriptor never listed.
                    "names" to homeSections(source),
                )
            }
        }
        val sections = mutableListOf<Map<String, Any?>>()
        if (fetchPopular) {
            sections += homeSection(source, "Popular") {
                runBlockingCompat { source.getPopularAnime(1) }
            }
        }
        if (fetchLatest) {
            sections += homeSection(source, "Latest") {
                runBlockingCompat { source.getLatestUpdates(1) }
            }
        }
        if (sections.isEmpty()) {
            sections += homeSection(source, "Popular") {
                runBlockingCompat { source.getPopularAnime(1) }
            }
        }
        return mapOf("sections" to sections, "names" to homeSections(source))
    }

    /**
     * Page `page` of one home row, for its "view more": `{section, page}` in,
     * `{items, hasNext}` out. Popular and Latest are the extension's own paged
     * lists and every other row a genre, so this is the same three paths the
     * home row's first page took, a page further on.
     */
    private suspend fun homePageResponse(source: AnimeSource, value: Any?): Map<String, Any?> {
        val request = value as? Map<*, *>
            ?: throw IllegalArgumentException("homePage needs {section, page}")
        val section = (request["section"] as? String)?.trim().orEmpty()
        val page = (request["page"] as? Number)?.toInt()?.coerceAtLeast(1) ?: 1
        val result = withContext(Dispatchers.IO) {
            when {
                section.equals("Latest", ignoreCase = true) -> source.getLatestUpdates(page)
                section.isEmpty() || section.equals("Popular", ignoreCase = true) ->
                    source.getPopularAnime(page)
                else -> genrePage(source, section, page)
            }
        }
        return mapOf(
            "items" to result.animes.map { it.toItemMap() },
            "hasNext" to result.hasNextPage,
        )
    }

    /** Page [page] of [genre]: its filter group checked alone, then a normal filtered search. */
    private suspend fun genrePage(source: AnimeSource, genre: String, page: Int = 1): AnimesPage {
        val filters = source.getFilterList()
        var found = false
        for (filter in filters.list) {
            if (filter !is AnimeFilter.Group<*>) continue
            if (!filter.name.contains("genr", ignoreCase = true)) continue
            val members = filter.state.filterIsInstance<AnimeFilter.CheckBox>()
            val target = members.firstOrNull { it.name.equals(genre, ignoreCase = true) }
                ?: continue
            for (member in members) member.state = false
            target.state = true
            found = true
            break
        }
        if (!found) throw IllegalArgumentException("no '$genre' filter on ${source.name}")
        return source.getSearchAnime(page, "", filters)
    }

    private inline fun homeSection(
        source: AnimeSource,
        name: String,
        fetch: () -> AnimesPage,
    ): Map<String, Any?> = try {
        homeSectionOf(name, fetch())
    } catch (error: Throwable) {
        homeSectionFailed(source, name, error)
    }

    /** One section's payload: the shared shape of the serial and parallel paths. */
    private fun homeSectionOf(name: String, page: AnimesPage): Map<String, Any?> = mapOf(
        "name" to name,
        "items" to page.animes.map { it.toItemMap() },
        "hasNext" to page.hasNextPage,
        "error" to null,
    )

    private fun homeSectionFailed(
        source: AnimeSource,
        name: String,
        error: Throwable,
    ): Map<String, Any?> {
        Log.w(TAG, "home '$name' failed for ${source.name}", error)
        return mapOf(
            "name" to name,
            "items" to emptyList<Any>(),
            // NCDFE-style messages name the class, not the missing type
            // underneath; carry two cause levels so the overlay is actionable.
            "error" to describeError(error),
        )
    }

    /** The parallel path's half: an already-taken section result. */
    private fun homeSectionResult(
        source: AnimeSource,
        name: String,
        result: Result<AnimesPage>,
    ): Map<String, Any?> = result.fold(
        onSuccess = { homeSectionOf(name, it) },
        onFailure = { homeSectionFailed(source, name, it) },
    )

    /** The error and its causes, innermost last: for spotting an rx UOE. */
    private fun Throwable.causeChain(): List<Throwable> {
        val chain = mutableListOf<Throwable>()
        var current: Throwable? = this
        while (current != null && chain.size < 8) {
            chain += current
            val next = current.cause
            current = next?.takeIf { it !== current && !chain.contains(it) }
        }
        return chain
    }

    private fun describeError(error: Throwable): String {
        val parts = mutableListOf<String>()
        var current: Throwable? = error
        var depth = 0
        while (current != null && depth < 3) {
            val text = current.message?.takeIf { it.isNotBlank() }
                ?: current.javaClass.simpleName
            // rx's wrapper text names the operator, not the failure it wraps.
            if (!text.contains("while emitting") &&
                (parts.isEmpty() || parts.last() != text)
            ) {
                parts += text
            }
            current = current.cause?.takeIf { it !== current }
            depth++
        }
        if (parts.isEmpty()) parts += error.javaClass.simpleName
        return parts.joinToString(" <- ")
    }

    private fun detailsResponse(source: AnimeSource, url: String): Map<String, Any?> {
        if (url.isEmpty()) throw IllegalArgumentException("details needs a url")
        val anime = SAnime.create().also {
            it.url = url
            it.initialized = false
        }
        val full = try {
            runBlockingCompat { source.getAnimeDetails(anime) }
        } catch (error: Throwable) {
            when {
                error.causeChain().any { it is UninitializedPropertyAccessException } -> {
                    // The parse hit a lateinit it never set (a page the
                    // selector did not recognise). The url we came with still
                    // opens the episode list; the title falls back to the
                    // list's own.
                    Log.w(TAG, "details left fields unset for ${source.name}: $url", error)
                    anime
                }
                // Sources that only implement the rx entry point: give it a
                // turn before calling the title unopenable.
                error.causeChain().none { it is UnsupportedOperationException } -> throw error
                else -> try {
                    @Suppress("DEPRECATION")
                    source.fetchAnimeDetails(anime).toBlocking().first()
                } catch (fallback: Throwable) {
                    throw error
                }
            }
        }
        // An extension's details parse may hand back a fresh SAnime without
        // copying `url` over; the episode list then dies on the lateinit.
        try {
            if (full.url.isBlank()) full.url = url
        } catch (_: UninitializedPropertyAccessException) {
            full.url = url
        }
        var episodesError: String? = null
        val episodes = try {
            runBlockingCompat { source.getEpisodeList(full) }
        } catch (error: Throwable) {
            val bridged = if (error.causeChain().any { it is UnsupportedOperationException }) {
                // Older extensions only implement the rx entry point.
                try {
                    @Suppress("DEPRECATION")
                    source.fetchEpisodeList(full).toBlocking().first()
                } catch (fallback: Throwable) {
                    Log.w(TAG, "episode list failed for ${source.name}: $url", fallback)
                    episodesError = describeError(fallback)
                    null
                }
            } else {
                Log.w(TAG, "episode list failed for ${source.name}: $url", error)
                // Carried to the details screen: an empty list under a greyed-out
                // Play button says nothing on its own.
                episodesError = describeError(error)
                null
            }
            bridged ?: emptyList()
        }
        val listedTitle = recentTitles[url]
        val title = (try {
            full.title
        } catch (_: UninitializedPropertyAccessException) {
            ""
        }).ifEmpty { listedTitle ?: "" }
        val result = mutableMapOf<String, Any?>(
            "type" to "ANIME",
            "name" to title,
            "posterUrl" to full.thumbnail_url,
            "backgroundPosterUrl" to full.background_url,
            "plot" to full.description,
            "tags" to full.genre?.split(',')?.mapNotNull { tag ->
                tag.trim().takeIf { it.isNotEmpty() }
            }.orEmpty(),
            "showStatus" to when (full.status) {
                SAnime.ONGOING -> "Ongoing"
                SAnime.COMPLETED, SAnime.PUBLISHING_FINISHED, SAnime.LICENSED -> "Completed"
                else -> null
            },
            "episodes" to episodes.map { it.toEpisodeMap() },
            "episodesError" to episodesError,
        )
        return result
    }

    private fun streamsResponse(source: AnimeSource, dataUrl: String): Map<String, Any?> {
        if (dataUrl.isEmpty()) throw IllegalArgumentException("loadStreams needs a url")
        val episode = SEpisode.create().also { it.url = dataUrl }
        val failure = StringBuilder()
        val videos = fetchVideos(source, episode, failure)
        if (videos.isEmpty()) {
            // Carry the chain's own failures into the message: "no streams" with
            // no cause sent the viewer hunting through logs for a 403 or an
            // UnsupportedOperation underneath.
            val cause = failure.toString().trim().trimEnd(';')
            val trail = HttpTrace.recent()
            throw IllegalStateException(
                buildString {
                    append(source.name)
                    append(" returned no streams for this episode")
                    if (cause.isNotEmpty() || trail.isNotEmpty()) append(" (")
                    if (cause.isNotEmpty()) append(cause)
                    if (trail.isNotEmpty()) {
                        if (cause.isNotEmpty()) append("; ")
                        append("recent: ").append(trail)
                    }
                    if (cause.isNotEmpty() || trail.isNotEmpty()) append(')')
                },
            )
        }
        // Every quality of one video usually carries the same tracks: listed
        // per video, a four-quality episode offered each subtitle four times.
        val subtitles = videos.flatMap { it.subtitleTracks }
            .filter { it.url.isNotBlank() }
            .distinctBy { it.url }
            .map { track -> mapOf("url" to track.url, "lang" to track.lang) }
        return mapOf(
            "links" to videos.mapNotNull { it.toLinkMap(source) },
            "subtitles" to subtitles,
        )
    }

    /**
     * The hoster chain (lib 16+) first — it is what current extensions
     * implement — then the episode-level video list the older rx bridge
     * still serves. Both are allowed to fail: whichever the extension
     * actually overrides is the one that answers.
     */
    /**
     * Every hoster's videos, resolved side by side, in the hosters' order.
     *
     * Each hoster is its own mirror: one that is down (a 404, a changed
     * embed, a captcha) must cost only its own links, as it does in Aniyomi.
     * Resolved one after another in a single chain, the first failure threw
     * away every working mirror and the episode read "no streams"; and five
     * mirrors meant five round trips back to back before anything played.
     */
    private suspend fun videosOfHosters(
        source: AnimeSource,
        hosters: List<Hoster>,
        failure: StringBuilder,
    ): List<Video> = coroutineScope {
        hosters.map { hoster ->
            async(Dispatchers.IO) {
                hoster.videoList?.let { return@async Result.success(it) }
                runCatching { source.getVideoList(hoster) }
            }
        }.mapIndexed { index, pending ->
            pending.await().getOrElse { error ->
                val name = hosters[index].hosterName.ifBlank { "hoster ${index + 1}" }
                Log.w(TAG, "${source.name}: $name failed", error)
                synchronized(failure) {
                    failure.append(name).append(": ")
                        .append(error.message ?: error.javaClass.simpleName).append("; ")
                }
                emptyList()
            }
        }.flatten()
    }

    private fun fetchVideos(
        source: AnimeSource,
        episode: SEpisode,
        failure: StringBuilder = StringBuilder(),
    ): List<Video> {
        val fromHosters = try {
            val hosters = runBlockingCompat { source.getHosterList(episode) }
            runBlockingCompat { videosOfHosters(source, hosters, failure) }
        } catch (error: Throwable) {
            Log.d(TAG, "hoster chain unavailable for ${source.name}: $error")
            failure.append("hoster: ").append(error.message ?: error.javaClass.simpleName).append("; ")
            emptyList()
        }
        if (fromHosters.isNotEmpty()) return fromHosters
        return try {
            runBlockingCompat { source.getVideoList(episode) }
        } catch (error: Throwable) {
            if (error.causeChain().any { it is UnsupportedOperationException }) {
                // Legacy sources only implement the rx entry point.
                try {
                    @Suppress("DEPRECATION")
                    return source.fetchVideoList(episode).toBlocking().first()
                } catch (fallback: Throwable) {
                    Log.w(TAG, "video list failed for ${source.name}", fallback)
                    failure.append("videoList: ")
                        .append(fallback.message ?: fallback.javaClass.simpleName)
                    return emptyList()
                }
            }
            Log.w(TAG, "video list failed for ${source.name}", error)
            failure.append("videoList: ").append(error.message ?: error.javaClass.simpleName)
            emptyList()
        }
    }

    // -- mapping ------------------------------------------------------------

    private fun SAnime.toItemMap(): Map<String, Any?> {
        // Both fields are lateinit on SAnimeImpl: a parse that skipped one
        // must not take the whole list down with it.
        val itemTitle = try {
            title
        } catch (_: UninitializedPropertyAccessException) {
            ""
        }
        val itemUrl = try {
            url
        } catch (_: UninitializedPropertyAccessException) {
            ""
        }
        if (itemUrl.isNotEmpty() && itemTitle.isNotEmpty()) recentTitles[itemUrl] = itemTitle
        return mapOf(
            "name" to itemTitle,
            "url" to itemUrl,
            "posterUrl" to thumbnail_url,
            "type" to "ANIME",
        )
    }

    private fun SEpisode.toEpisodeMap(): Map<String, Any?> {
        // lateinit on SEpisodeImpl too: one half-filled episode row becomes an
        // empty field, not a failed details page.
        val episodeUrl = try {
            url
        } catch (_: UninitializedPropertyAccessException) {
            ""
        }
        val episodeName = try {
            name
        } catch (_: UninitializedPropertyAccessException) {
            ""
        }
        return mapOf(
            "data" to episodeUrl,
            "name" to episodeName,
            "episode" to episode_number.toDouble(),
            "season" to 1,
            "date" to date_upload.takeIf { it > 0L },
            "description" to summary,
            "posterUrl" to preview_url,
        )
    }

    /**
     * One playable link. Headers are the video's own, else the source's —
     * Aniyomi's player does exactly this (`video.headers ?: source.headers`),
     * and extensions are written against it: most set the Referer and
     * User-Agent their CDN checks once, on the source, and leave each video's
     * headers null. Sent without them, those CDNs answer 403. First value per
     * name, as Aniyomi sends.
     */
    private fun Video.toLinkMap(source: AnimeSource): Map<String, Any?>? {
        val target = videoUrl.takeIf { it.isNotBlank() && it != "null" }
            ?: return null
        val sent = headers ?: (source as? AnimeHttpSource)?.headers
        val headers = sent?.toMultimap().orEmpty()
            .mapValues { (_, values) -> values.firstOrNull().orEmpty() }
            .filterValues { it.isNotBlank() }
        return mapOf(
            "url" to target,
            "name" to videoTitle.ifBlank { "Link" },
            "quality" to resolution,
            "type" to when {
                target.contains(".m3u8") -> "M3U8"
                target.contains(".mp4") -> "MP4"
                else -> null
            },
            "headers" to headers.ifEmpty { null },
        )
    }

    // -- engine-side install (the `download` verb) --------------------------

    private fun downloadPackage(context: Context, jarUrl: String, item: Map<String, Any?>) {
        val id = jarUrl.hashCode()
        val targetPath = item["path"] as? String
        val target = if (targetPath != null) {
            File(targetPath).apply { parentFile?.mkdirs() }
        } else {
            packageFile(context, jarUrl)
        }
        emit(
            mapOf(
                "event" to "downloadProgress",
                "id" to id,
                "jarUrl" to jarUrl,
                "file" to target.absolutePath,
                "size" to 0L,
            ),
        )
        try {
            downloadTo(jarUrl, target)
            emit(
                mapOf(
                    "event" to "downloadFinished",
                    "id" to id,
                    "jarUrl" to jarUrl,
                    "file" to target.absolutePath,
                    "size" to target.length(),
                ),
            )
        } catch (error: Throwable) {
            emit(
                mapOf(
                    "event" to "downloadFailed",
                    "id" to id,
                    "jarUrl" to jarUrl,
                    "error" to (error.message ?: "download failed"),
                ),
            )
            throw error
        }
    }

    // -- plumbing -----------------------------------------------------------

    private fun packageFile(context: Context, jarUrl: String): File {
        val dir = File(context.cacheDir, "aniyomi").apply { mkdirs() }
        val digest = MessageDigest.getInstance("SHA-1")
            .digest(jarUrl.toByteArray())
            .joinToString("") { "%02x".format(it) }
        return File(dir, "$digest.apk")
    }

    /** Deletes [jarUrl]'s cached package and what ART compiled from it. */
    private fun forgetPackage(context: Context, jarUrl: String) {
        val file = packageFile(context, jarUrl)
        val stem = file.nameWithoutExtension
        runCatching {
            file.setWritable(true)
            file.delete()
        }
        // DexClassLoader (API 26+) writes oat/<isa>/<stem>.{odex,vdex,art}
        // beside the package.
        File(file.parentFile, "oat").walkBottomUp()
            .filter { it.isFile && it.name.startsWith("$stem.") }
            .forEach { runCatching { it.delete() } }
    }

    private fun fetchPackage(context: Context, jarUrl: String): File {
        val file = packageFile(context, jarUrl)
        if (!(file.isFile && file.length() > 0)) {
            downloadTo(jarUrl, file)
        }
        // ART refuses to open a dex file the app is allowed to write
        // ("Writable dex file ... is not allowed", Android 10+). Aniyomi's
        // loader marks its copies read-only for exactly this reason.
        if (file.canWrite() && !file.setReadOnly()) {
            throw IOException("cannot mark ${file.name} read-only for the dex loader")
        }
        return file
    }

    private fun downloadTo(jarUrl: String, target: File) {
        // http(s) in production, file: for local testing — both hand over a
        // stream; only the HTTP kind has statuses and redirects to check.
        val connection = URL(jarUrl).openConnection()
        connection.connectTimeout = 30_000
        connection.readTimeout = 60_000
        if (connection !is HttpURLConnection) {
            placeConnection(connection, target)
            return
        }
        connection.instanceFollowRedirects = true
        connection.setRequestProperty(
            "User-Agent",
            "SkyStream-Aniyomi/" + android.os.Build.VERSION.RELEASE,
        )
        try {
            if (connection.responseCode !in 200..299) {
                throw IOException("HTTP ${connection.responseCode} fetching $jarUrl")
            }
            placeConnection(connection, target)
        } finally {
            connection.disconnect()
        }
    }

    /** Streams [connection] into [target] through a `.part` file, so a half-fetched jar never lands. */
    private fun placeConnection(connection: URLConnection, target: File) {
        val temp = File(target.parentFile, target.name + ".part")
        connection.inputStream.use { input ->
            temp.outputStream().use { output -> input.copyTo(output) }
        }
        if (!temp.renameTo(target)) {
            target.delete()
            if (!temp.renameTo(target)) throw IOException("cannot place $target")
        }
    }

    private fun emit(event: Map<String, Any?>) {
        try {
            listener?.invoke(event)
        } catch (error: Throwable) {
            Log.w(TAG, "event delivery failed: $event", error)
        }
    }


    /** Runs the source-api's suspend calls from the engine's handlers. */
    private fun <T> runBlockingCompat(block: suspend () -> T): T =
        kotlinx.coroutines.runBlocking { block() }

    // -- classloaders -------------------------------------------------------

    /**
     * One loaded extension package: the loader that defines its classes, the
     * package path a parent-first retry is rebuilt from, and the release
     * unload calls.
     */
    interface ExtensionPackage {
        val classLoader: ClassLoader
        val packagePath: String
        fun close()
    }

    /**
     * Builds extension loaders for the platform underneath. Android hands the
     * APK to PathClassLoader (dex built in); the desktop sidecar converts DEX
     * to a jar first and loads that. The platform registers one before any
     * jar is loaded.
     */
    interface LoaderFactory {
        fun childFirst(packagePath: String, host: ClassLoader): ExtensionPackage
        fun parentFirst(packagePath: String, host: ClassLoader): ExtensionPackage
    }

    private var loaderFactory: LoaderFactory? = null

    fun setLoaderFactory(factory: LoaderFactory) {
        loaderFactory = factory
    }

    private fun newChildFirst(packagePath: String, host: ClassLoader): ExtensionPackage =
        loaderFactory?.childFirst(packagePath, host)
            ?: throw IllegalStateException("extension loader factory is not registered")

    private fun newParentFirst(packagePath: String, host: ClassLoader): ExtensionPackage =
        loaderFactory?.parentFirst(packagePath, host)
            ?: throw IllegalStateException("extension loader factory is not registered")

    /** The lib versions Aniyomi's loader accepts; older ones are attempted too. */
    private const val MIN_LIB_VERSION = 13.0
}
