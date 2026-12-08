package aniyomi.core.common.torrent

import aniyomi.core.common.torrent.model.Torrent
import java.io.InputStream

/** The torrent server is not hosted by this app: magnet paths fail cleanly. */
class DisabledTorrServerException : Exception(
    "This build does not host a torrent server",
)

/** Reads a `.torrent`'s metadata without a server. */
object TorrentHelpers {
    fun parseTorrentDetailsFromTorrentFileContent(input: InputStream): Torrent {
        throw UnsupportedOperationException("Torrent file parsing is not available in this build")
    }
}

/** The magnet-add call TorrentUtils makes before falling back to an error. */
interface TorrentServerApi {
    suspend fun addTorrent(
        url: String,
        title: String,
        savePath: String,
        category: String,
        start: Boolean,
    ): Torrent

    companion object {
        val Stub: TorrentServerApi = object : TorrentServerApi {
            override suspend fun addTorrent(
                url: String,
                title: String,
                savePath: String,
                category: String,
                start: Boolean,
            ): Torrent = throw DisabledTorrServerException()
        }
    }
}
