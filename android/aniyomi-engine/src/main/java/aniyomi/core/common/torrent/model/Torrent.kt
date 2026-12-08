package aniyomi.core.common.torrent.model

/** The subset of a torrent's metadata TorrentUtils reads. */
data class Torrent(
    val title: String = "",
    val hash: String = "",
    val torrentSize: Long = -1,
    val trackers: List<String> = emptyList(),
    val fileStats: List<FileStat> = emptyList(),
) {
    data class FileStat(
        val path: String = "",
        val id: Int = 0,
        val length: Long = 0,
    )
}
