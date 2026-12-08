package eu.kanade.tachiyomi.animesource

/**
 * The screen extension settings are built into. Resolved to androidx's real
 * class rather than Aniyomi's expect/actual pair: this module is a plain
 * Android library, so the actual (a typealias) is all that is needed.
 */
typealias PreferenceScreen = androidx.preference.PreferenceScreen
