# Extension APKs resolve these against the host at runtime — through the
# classloader and by reflection — so R8 may neither rename nor strip them.
-keep class eu.kanade.tachiyomi.** { *; }
# Extension APKs link the Injekt DI facade (InjektKt.getInjekt,
# FullTypeReference, InjektFactory) against the host by exact name.
-keep class uy.kohesive.injekt.** { *; }
-dontwarn uy.kohesive.**
-keep class tachiyomi.** { *; }
-keep class mihon.** { *; }
-keep class aniyomi.core.** { *; }
-keep class logcat.** { *; }
-keep class dev.akash.skystream.aniyomi.** { *; }
-keep class org.jsoup.** { *; }
-keep class rx.** { *; }
-dontwarn org.jsoup.**
-dontwarn rx.**
-dontwarn fi.iki.elonen.**
-keep class fi.iki.elonen.** { *; }
