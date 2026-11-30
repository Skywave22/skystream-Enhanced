package eu.kanade.tachiyomi.animesource.utils

import dev.akash.skystream.aniyomi.AniyomiEnv
import android.content.Context
import android.content.SharedPreferences
import eu.kanade.tachiyomi.animesource.AnimeSource

/**
 * Gets preference key for source with [id].
 */
fun preferencesKey(id: Long) = "source_$id"

/**
 * Gets preference key for source.
 */
fun AnimeSource.preferencesKey(): String = preferencesKey(id)

/**
 * Gets instance of [SharedPreferences] scoped to the specific source key.
 */
fun sourcePreferences(key: String): SharedPreferences =
    AniyomiEnv.requireApplication().getSharedPreferences(key, Context.MODE_PRIVATE)

/**
 * Gets instance of [SharedPreferences] scoped to the specific source.
 *
 * @since extensions-lib 16
 */
fun AnimeSource.sourcePreferences(): SharedPreferences = sourcePreferences(preferencesKey())

/**
 * Gets instance of [SharedPreferences] scoped to the specific source id.
 *
 * @since extensions-lib 16
 *
 * @param id source id which the [SharedPreferences] is scoped to.
 */
fun sourcePreferences(id: Long): SharedPreferences = sourcePreferences(preferencesKey(id))
