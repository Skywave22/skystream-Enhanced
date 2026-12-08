package tachiyomi.core.common.util.lang

import rx.Observable
import eu.kanade.tachiyomi.network.awaitSingleOnce

/** The bridge Aniyomi's source-api calls to run legacy rx `fetch*` methods. */
suspend fun <T> Observable<T>.awaitSingle(): T = awaitSingleOnce()
