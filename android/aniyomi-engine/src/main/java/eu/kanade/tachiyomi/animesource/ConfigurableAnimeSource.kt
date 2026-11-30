package eu.kanade.tachiyomi.animesource

import dev.akash.skystream.aniyomi.AniyomiEnv
import android.content.Context
import android.content.SharedPreferences

interface ConfigurableAnimeSource : AnimeSource {

    /**
     * Gets instance of [SharedPreferences] scoped to the specific source.
     *
     * @since extensions-lib 1.5
     */
    fun getSourcePreferences(): SharedPreferences =
        AniyomiEnv.requireApplication().getSharedPreferences(preferenceKey(), Context.MODE_PRIVATE)

    fun setupPreferenceScreen(screen: PreferenceScreen)
}

fun ConfigurableAnimeSource.preferenceKey(): String = "source_$id"

// TODO: use getSourcePreferences once all extensions are on ext-lib 1.5
fun ConfigurableAnimeSource.sourcePreferences(): SharedPreferences =
    AniyomiEnv.requireApplication().getSharedPreferences(preferenceKey(), Context.MODE_PRIVATE)

fun sourcePreferences(key: String): SharedPreferences =
    AniyomiEnv.requireApplication().getSharedPreferences(key, Context.MODE_PRIVATE)
