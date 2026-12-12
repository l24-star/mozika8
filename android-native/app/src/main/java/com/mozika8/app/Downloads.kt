package com.mozika8.app

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.media.MediaMetadataRetriever
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import okhttp3.Request
import com.mozika8.app.ui.formatDuration
import java.io.File
import java.util.UUID

object Downloads {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var app: Context? = null

    private val _jobs = MutableStateFlow<List<DownloadJob>>(emptyList())
    val jobs: StateFlow<List<DownloadJob>> = _jobs

    private val calls = java.util.concurrent.ConcurrentHashMap<String, okhttp3.Call>()

    fun init(context: Context) {
        app = context.applicationContext
    }

    /** Stops an in-flight download. Partial files are deleted. */
    fun cancel(id: String) {
        runCatching { calls[id]?.cancel() }
        patch(id) { it.copy(status = "cancelled", message = "Cancelled") }
    }

    private fun patch(id: String, block: (DownloadJob) -> DownloadJob) {
        _jobs.value = _jobs.value.map { if (it.id == id) block(it) else it }
    }

    fun enqueue(hit: Hit, url: String) {
        val ctx = app ?: return
        if (url.isBlank()) {
            _jobs.value = listOf(
                DownloadJob(title = hit.title, status = "failed", message = "No audio URL for this result.")
            ) + _jobs.value
            return
        }
        val job = DownloadJob(
            title = hit.title,
            artist = hit.artist,
            artwork = hit.artwork,
            url = url,
            status = "queued"
        )
        _jobs.value = listOf(job) + _jobs.value
        scope.launch { run(ctx, job, hit) }
    }

    fun clearFinished() {
        _jobs.value = _jobs.value.filterNot { it.status == "done" || it.status == "cancelled" }
    }

    private fun sanitize(s: String): String {
        val cleaned = s.replace(Regex("[\\\\/:*?\"<>|]"), " ").replace(Regex("\\s+"), " ").trim()
        return cleaned.take(90).ifBlank { "MOZIKA 8 track" }
    }

    private fun extFor(url: String, contentType: String): String {
        val path = url.substringBefore('?').lowercase()
        val known = listOf("mp3", "m4a", "aac", "wav", "ogg", "oga", "flac", "opus", "webm")
        known.firstOrNull { path.endsWith(".$it") }?.let { return it }
        val ct = contentType.lowercase()
        return when {
            ct.contains("mpeg") -> "mp3"
            ct.contains("mp4") || ct.contains("m4a") -> "m4a"
            ct.contains("aac") -> "aac"
            ct.contains("flac") -> "flac"
            ct.contains("ogg") -> "ogg"
            ct.contains("wav") -> "wav"
            else -> "m4a"
        }
    }

    private fun mimeFor(ext: String): String = when (ext) {
        "mp3" -> "audio/mpeg"
        "m4a", "mp4" -> "audio/mp4"
        "aac" -> "audio/aac"
        "wav" -> "audio/x-wav"
        "ogg", "oga" -> "audio/ogg"
        "flac" -> "audio/flac"
        "opus" -> "audio/opus"
        else -> "audio/*"
    }

    private fun run(ctx: Context, job: DownloadJob, hit: Hit) {
        patch(job.id) { it.copy(status = "running", progress = 2, message = "Connecting") }
        val temp = File(ctx.cacheDir, "dl-${job.id}.tmp")
        var displayName = ""
        val call = Api.client().newCall(
            Request.Builder()
                .url(job.url)
                .header("User-Agent", "Mozilla/5.0 (Linux; Android 13) MOZIKA8/1.0")
                .build()
        )
        calls[job.id] = call
        try {
            call.execute().use { res ->
                if (!res.isSuccessful) error("Server returned ${res.code}")
                val body = res.body ?: error("Empty response")
                val total = body.contentLength()
                val type = res.header("Content-Type").orEmpty()
                val ext = extFor(job.url, type)
                displayName = "${sanitize(job.title)} - ${sanitize(job.artist.ifBlank { "MOZIKA 8" })}" +
                    (if (hit.isPreview) " (30s preview)" else "") + ".$ext"

                body.byteStream().use { input ->
                    temp.outputStream().use { out ->
                        val buffer = ByteArray(64 * 1024)
                        var read: Int
                        var written = 0L
                        var lastTick = 0L
                        while (input.read(buffer).also { read = it } > 0) {
                            out.write(buffer, 0, read)
                            written += read
                            val now = System.currentTimeMillis()
                            if (now - lastTick > 250) {
                                lastTick = now
                                val pct = if (total > 0) ((written * 100) / total).toInt().coerceIn(2, 96) else 50
                                patch(job.id) {
                                    it.copy(
                                        progress = pct,
                                        message = if (total > 0) "${pct}%"
                                        else "${"%.1f".format(written / 1048576f)} MB"
                                    )
                                }
                            }
                        }
                    }
                }
            }

            val uri = saveToLibrary(ctx, temp, displayName)
            var duration = 0L
            runCatching {
                val mmr = MediaMetadataRetriever()
                mmr.setDataSource(ctx, Uri.parse(uri))
                duration = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                    ?.toLongOrNull() ?: 0L
                mmr.release()
            }
            val track = Track(
                title = job.title,
                artist = job.artist,
                artwork = job.artwork,
                uri = uri,
                durationMs = duration,
                source = if (hit.isPreview) "preview" else "download"
            )
            Store.addTrack(track)
            patch(job.id) {
                it.copy(
                    progress = 100,
                    status = "done",
                    message = if (hit.isPreview)
                        "Saved 30-second preview" + if (duration > 0) " · ${formatDuration(duration)}" else ""
                    else "Saved" + if (duration > 0) " · ${formatDuration(duration)}" else "",
                    trackId = track.id
                )
            }
        } catch (e: Exception) {
            patch(job.id) {
                if (it.status == "cancelled") it
                else it.copy(status = "failed", message = e.message ?: "Download failed")
            }
        } finally {
            calls.remove(job.id)
            temp.delete()
        }
    }

    private fun saveToLibrary(ctx: Context, temp: File, displayName: String): String {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Audio.Media.DISPLAY_NAME, displayName)
                put(MediaStore.Audio.Media.MIME_TYPE, mimeFor(displayName.substringAfterLast('.')))
                put(MediaStore.Audio.Media.RELATIVE_PATH, "Music/MOZIKA 8")
                put(MediaStore.Audio.Media.IS_MUSIC, 1)
            }
            val collection = MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            val uri = ctx.contentResolver.insert(collection, values) ?: error("Could not add to Music")
            ctx.contentResolver.openOutputStream(uri)?.use { out ->
                temp.inputStream().use { it.copyTo(out) }
            } ?: error("Could not write the audio file")
            uri.toString()
        } else {
            @Suppress("DEPRECATION")
            val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC), "MOZIKA 8")
            dir.mkdirs()
            val out = File(dir, displayName)
            temp.inputStream().use { input -> out.outputStream().use { input.copyTo(it) } }
            MediaScannerConnection.scanFile(ctx, arrayOf(out.absolutePath), null, null)
            Uri.fromFile(out).toString()
        }
    }

    /* ---------------- local file import ---------------- */

    fun importLocal(context: Context, uris: List<Uri>): Int {
        var added = 0
        val artDir = File(context.filesDir, "art").apply { mkdirs() }
        uris.forEach { uri ->
            try {
                context.contentResolver.takePersistableUriPermission(
                    uri, Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            } catch (_: Exception) { }

            var display = "Untitled"
            try {
                context.contentResolver.query(uri, null, null, null, null)?.use { c ->
                    val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0 && c.moveToFirst()) display = c.getString(idx) ?: display
                }
            } catch (_: Exception) { }

            var title = display.substringBeforeLast('.').replace('_', ' ').trim()
            var artist = ""
            var album = ""
            var duration = 0L
            var artPath = ""

            try {
                val mmr = MediaMetadataRetriever()
                mmr.setDataSource(context, uri)
                title = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_TITLE)
                    ?.takeIf { it.isNotBlank() } ?: title
                artist = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST).orEmpty()
                album = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUM).orEmpty()
                duration = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                    ?.toLongOrNull() ?: 0L
                val picture = mmr.embeddedPicture
                if (picture != null && picture.isNotEmpty()) {
                    val artFile = File(artDir, "art-${UUID.randomUUID()}.jpg")
                    artFile.writeBytes(picture)
                    artPath = artFile.absolutePath
                }
                mmr.release()
            } catch (_: Exception) { }

            val addedOk = Store.addTrack(
                Track(
                    title = title.ifBlank { "Untitled" },
                    artist = artist,
                    album = album,
                    artwork = artPath,
                    uri = uri.toString(),
                    durationMs = duration,
                    source = "local"
                )
            )
            if (addedOk) added++
        }
        return added
    }

    fun deleteFromLibrary(context: Context, track: Track) {
        runCatching {
            if (track.uri.startsWith("content://")) {
                context.contentResolver.delete(Uri.parse(track.uri), null, null)
            } else if (track.uri.startsWith("file://")) {
                File(Uri.parse(track.uri).path ?: return@runCatching).delete()
            }
        }
    }
}
