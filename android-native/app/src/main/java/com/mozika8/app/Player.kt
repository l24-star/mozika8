package com.mozika8.app

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import androidx.core.content.ContextCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import java.io.File

data class PlayerUiState(
    val ready: Boolean = false,
    val mediaId: String = "",
    val title: String = "",
    val artist: String = "",
    val artwork: String = "",
    val isPlaying: Boolean = false,
    val positionMs: Long = 0L,
    val durationMs: Long = 0L,
    val shuffle: Boolean = false,
    val repeatMode: Int = Player.REPEAT_MODE_OFF,
    val index: Int = 0,
    val count: Int = 0
) {
    val hasItem: Boolean get() = mediaId.isNotBlank()
    val isLibraryTrack: Boolean get() = hasItem && !mediaId.startsWith("ext:")
}

object Play {
    private var controller: MediaController? = null
    private var pollJob: Job? = null
    private var pendingStart = 0

    private val _state = MutableStateFlow(PlayerUiState())
    val state: StateFlow<PlayerUiState> = _state

    private var lastMediaId = ""

    fun init(context: Context) {
        if (controller != null) return
        val token = SessionToken(context, ComponentName(context, PlaybackService::class.java))
        val future = MediaController.Builder(context, token).buildAsync()
        future.addListener({
            runCatching {
                controller = future.get()
                controller?.addListener(object : Player.Listener {
                    override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
                        mediaItem?.mediaId?.let { id ->
                            if (!id.startsWith("ext:")) Store.touch(id)
                        }
                        update()
                    }
                    override fun onIsPlayingChanged(isPlaying: Boolean) = update()
                })
                update()
                startPolling()
            }
        }, ContextCompat.getMainExecutor(context))
    }

    private fun startPolling() {
        if (pollJob != null) return
        pollJob = CoroutineScope(Dispatchers.Main).launch {
            while (true) {
                update()
                delay(450)
            }
        }
    }

    private fun update() {
        val c = controller ?: return
        val item = c.currentMediaItem
        val meta = item?.mediaMetadata
        val id = item?.mediaId.orEmpty()
        val s = PlayerUiState(
            ready = true,
            mediaId = id,
            title = meta?.title?.toString().orEmpty(),
            artist = meta?.artist?.toString().orEmpty(),
            artwork = meta?.artworkUri?.toString().orEmpty(),
            isPlaying = c.isPlaying,
            positionMs = c.currentPosition.coerceAtLeast(0L),
            durationMs = c.duration.takeIf { it > 0 } ?: 0L,
            shuffle = c.shuffleModeEnabled,
            repeatMode = c.repeatMode,
            index = c.currentMediaItemIndex,
            count = c.mediaItemCount
        )
        if (id != lastMediaId) {
            lastMediaId = id
        }
        _state.value = s
    }

    fun artworkModel(): Any? = artworkModel(_state.value.artwork)

    fun artworkModel(path: String): Any? {
        if (path.isBlank()) return null
        return if (path.startsWith("http")) path
        else if (path.startsWith("file://")) File(Uri.parse(path).path ?: return null)
        else if (path.startsWith("content://")) Uri.parse(path)
        else File(path)
    }

    private fun mediaItem(t: Track): MediaItem {
        val art: Uri? = when {
            t.artwork.startsWith("http") -> Uri.parse(t.artwork)
            t.artwork.startsWith("file://") -> Uri.parse(t.artwork)
            t.artwork.startsWith("content://") -> Uri.parse(t.artwork)
            t.artwork.isNotBlank() -> Uri.fromFile(File(t.artwork))
            else -> null
        }
        return MediaItem.Builder()
            .setMediaId(t.id)
            .setUri(t.uri)
            .setMediaMetadata(
                MediaMetadata.Builder()
                    .setTitle(t.title)
                    .setArtist(t.artist.ifBlank { "Unknown artist" })
                    .setAlbumTitle(t.album)
                    .setArtworkUri(art)
                    .build()
            )
            .build()
    }

    fun playTracks(tracks: List<Track>, startIndex: Int = 0) {
        val c = controller ?: return
        if (tracks.isEmpty()) return
        val items = tracks.map { mediaItem(it) }
        val start = startIndex.coerceIn(0, items.lastIndex)
        c.setMediaItems(items, start, 0L)
        c.prepare()
        c.play()
        update()
    }

    fun playExternal(id: String, title: String, artist: String, artwork: String, url: String) {
        val c = controller ?: return
        val art: Uri? = when {
            artwork.startsWith("http") || artwork.startsWith("content://") || artwork.startsWith("file://") -> Uri.parse(artwork)
            artwork.isNotBlank() -> Uri.fromFile(File(artwork))
            else -> null
        }
        val item = MediaItem.Builder()
            .setMediaId("ext:$id")
            .setUri(url)
            .setMediaMetadata(
                MediaMetadata.Builder()
                    .setTitle(title)
                    .setArtist(artist.ifBlank { "Preview" })
                    .setArtworkUri(art)
                    .build()
            )
            .build()
        c.setMediaItem(item)
        c.prepare()
        c.play()
        update()
    }

    fun toggle() {
        val c = controller ?: return
        if (c.isPlaying) c.pause() else c.play()
    }

    fun next() { controller?.seekToNextMediaItem() }
    fun prev() { controller?.seekToPreviousMediaItem() }
    fun seekTo(ms: Long) { controller?.seekTo(ms) }
    fun toggleShuffle() {
        val c = controller ?: return
        c.shuffleModeEnabled = !c.shuffleModeEnabled
    }
    fun cycleRepeat() {
        val c = controller ?: return
        c.repeatMode = when (c.repeatMode) {
            Player.REPEAT_MODE_OFF -> Player.REPEAT_MODE_ALL
            Player.REPEAT_MODE_ALL -> Player.REPEAT_MODE_ONE
            else -> Player.REPEAT_MODE_OFF
        }
    }
    fun stop() { controller?.stop(); controller?.clearMediaItems() }
}
