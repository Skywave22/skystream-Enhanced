// The in-process Aniyomi extension engine: vendored source-api + the JVM
// loader behind dev.akash.skystream/aniyomi. A library so its keep rules
// travel to :app through consumer-rules.pro.
plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.serialization")
}

android {
    namespace = "dev.akash.skystream.aniyomi"
    compileSdk = 37

    defaultConfig {
        minSdk = 24
        consumerProguardFiles("consumer-rules.pro")
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

dependencies {
    // Versions match the host ecosystem (cs3_engine/app-shims) so Gradle
    // resolves one copy across the APK.
    implementation("com.squareup.okhttp3:okhttp:5.3.2")
    implementation("org.jsoup:jsoup:1.18.3")
    implementation("io.reactivex:rxjava:1.3.8")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.11.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.13.0")
    // Extensions compile against the json jar that still carries the okio
    // bridges; 1.9+ split them out, and AnimeOnsen's parseAs needs
    // kotlinx.serialization.json.okio.OkioStreamsKt at runtime.
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json-okio:1.13.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-protobuf:1.13.0")
    implementation("org.nanohttpd:nanohttpd:2.3.1")
    implementation("androidx.preference:preference-ktx:1.2.1")
    // Extensions reach for QuickJS when unpacking obfuscated players.
    implementation("app.cash.quickjs:quickjs-android:0.9.2")
}
