package dev.akash.skystream.aniyomi

import android.app.Application

/**
 * The [Application] the vendored source-api reaches for when an extension asks
 * for its SharedPreferences. Set once by [AniyomiEngine.register]; the engine
 * runs inside the host app, so there is no DI container to hold it.
 */
object AniyomiEnv {
    @Volatile
    private var app: Application? = null

    fun install(application: Application) {
        app = application
    }

    fun requireApplication(): Application =
        app ?: throw IllegalStateException("Aniyomi engine is not registered")
}
