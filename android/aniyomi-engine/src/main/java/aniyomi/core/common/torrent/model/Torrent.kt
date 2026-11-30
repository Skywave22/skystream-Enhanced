package aniyomi.core.common.torrent.model

/** The subset of a torrent's metadata TorrentUtils reads. */
data class Torrent(
    val title: String? = null,
    val hash: String? = null,
    val torrentSize: Long? = null,
    val trackers: List<String>? = null,
    val fileStats: List<FileStat>? = null,
) {
    data class FileStat(
        val path: String? = null,
        val id: Int? = null,
        val length: Long? = null,
    )
}
