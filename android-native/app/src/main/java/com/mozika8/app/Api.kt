package com.mozika8.app

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.TimeUnit

data class Hit(
    val id: String,
    val title: String,
    val artist: String = "",
    val album: String = "",
    val artwork: String = "",
    /** Length of the audio MOZIKA 8 can really play. Previews are 30 s. */
    val durationMs: Long = 0L,
    /** Length the catalog advertises for the full song. Never used as play time. */
    val fullDurationMs: Long = 0L,
    val previewUrl: String = "",
    val source: String = "deezer",
    val direct: Boolean = false,
    /** Official page for links MOZIKA 8 can show but not download. */
    val pageUrl: String = "",
    val notice: String = ""
) {
    val isPreview: Boolean get() = (source == "deezer" || source == "apple") && previewUrl.isNotBlank()
    val canPlay: Boolean get() = previewUrl.isNotBlank()
    val canSave: Boolean get() = canPlay || direct
    val timeText: String get() = if (durationMs > 0) formatSeconds(durationMs) else ""
    val fullText: String get() = if (fullDurationMs > 0) formatSeconds(fullDurationMs) else ""
}

private fun formatSeconds(ms: Long): String {
    val total = ms / 1000
    return "%d:%02d".format(total / 60, total % 60)
}

data class ResolveResult(val hit: Hit? = null, val error: String = "")

object Api {
    private val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .followRedirects(true)
        .build()

    private const val UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) MOZIKA8/1.0"

    fun client(): OkHttpClient = client

    private fun getJson(url: String): JSONObject? {
        return try {
            val req = Request.Builder()
                .url(url)
                .header("User-Agent", UA)
                .header("Accept", "application/json")
                .build()
            client.newCall(req).execute().use { res ->
                if (!res.isSuccessful) null else JSONObject(res.body?.string() ?: return null)
            }
        } catch (e: Exception) {
            null
        }
    }

    private fun deezerHit(o: JSONObject): Hit {
        val artist = o.optJSONObject("artist")?.optString("name").orEmpty()
        val albumObj = o.optJSONObject("album")
        val album = albumObj?.optString("title").orEmpty()
        var art = albumObj?.optString("cover_xl").orEmpty()
        if (art.isBlank()) art = albumObj?.optString("cover_big").orEmpty()
        val preview = o.optString("preview")
        return Hit(
            id = o.optString("id"),
            title = o.optString("title"),
            artist = artist,
            album = album,
            artwork = art,
            durationMs = if (preview.isBlank()) 0L else 30_000L,
            fullDurationMs = o.optLong("duration") * 1000L,
            previewUrl = preview,
            source = "deezer",
            pageUrl = o.optString("link")
        )
    }

    private fun itunesHit(o: JSONObject): Hit {
        val art = o.optString("artworkUrl100").replace("100x100", "600x600")
        val preview = o.optString("previewUrl")
        return Hit(
            id = o.optString("trackId"),
            title = o.optString("trackName"),
            artist = o.optString("artistName"),
            album = o.optString("collectionName"),
            artwork = art,
            durationMs = if (preview.isBlank()) 0L else 30_000L,
            fullDurationMs = o.optLong("trackTimeMillis"),
            previewUrl = preview,
            source = "apple",
            pageUrl = o.optString("trackViewUrl")
        )
    }

    suspend fun search(term: String): List<Hit> = withContext(Dispatchers.IO) {
        if (term.isBlank()) return@withContext emptyList()
        val q = term.trim()

        // Deezer first: full metadata + official 30s previews.
        val dz = getJson("https://api.deezer.com/search?q=${enc(q)}&limit=30")
        val out = mutableListOf<Hit>()
        dz?.optJSONArray("data")?.let { arr ->
            for (i in 0 until arr.length()) {
                runCatching { out.add(deezerHit(arr.getJSONObject(i))) }
            }
        }
        if (out.isNotEmpty()) {
            runCatching { out.addAll(archiveSearch(q)) }
            return@withContext out
        }

        val it = getJson("https://itunes.apple.com/search?term=${enc(q)}&media=music&entity=song&limit=30")
        it?.optJSONArray("results")?.let { arr ->
            for (i in 0 until arr.length()) {
                runCatching { out.add(itunesHit(arr.getJSONObject(i))) }
            }
        }
        runCatching { out.addAll(archiveSearch(q)) }
        out
    }

    /**
     * Free, fully downloadable music from archive.org collections that publish
     * Creative Commons / public-domain audio (netlabels, open-source audio, live
     * music archive). These are real full-length files, not previews.
     */
    private suspend fun archiveSearch(term: String): List<Hit> = coroutineScope {
        val q = "mediatype:(audio) AND (collection:(opensource_audio) OR collection:(netlabels) " +
            "OR collection:(etree) OR collection:(audio_music)) AND " +
            "(title:($term) OR creator:($term))"
        val json = getJson(
            "https://archive.org/advancedsearch.php?q=${enc(q)}" +
                "&fl[]=identifier&fl[]=title&fl[]=creator&rows=10&page=1&output=json"
        ) ?: return@coroutineScope emptyList()
        val docs = json.optJSONObject("response")?.optJSONArray("docs") ?: return@coroutineScope emptyList()
        val ids = (0 until docs.length()).mapNotNull { i ->
            val d = docs.optJSONObject(i) ?: return@mapNotNull null
            val id = d.optString("identifier")
            if (id.isBlank()) return@mapNotNull null
            val creator = d.opt("creator")?.let { c ->
                when (c) {
                    is JSONArray -> (0 until c.length()).mapNotNull { c.optString(it).takeIf(String::isNotBlank) }
                        .joinToString(", ")
                    else -> c.toString()
                }
            }.orEmpty()
            Triple(id, d.optString("title"), creator)
        }
        ids.map { (id, title, creator) ->
            async { runCatching { archiveItem(id, title, creator) }.getOrNull() }
        }.awaitAll().filterNotNull()
    }

    private fun lengthMs(text: String): Long {
        if (text.isBlank()) return 0
        return if (text.contains(":")) {
            var total = 0.0
            for (part in text.split(":")) {
                val v = part.toDoubleOrNull() ?: return 0
                total = total * 60 + v
            }
            (total * 1000).toLong()
        } else {
            ((text.toDoubleOrNull() ?: return 0) * 1000).toLong()
        }
    }

    private fun archiveItem(identifier: String, title: String, creator: String): Hit? {
        val json = getJson("https://archive.org/metadata/${enc(identifier)}") ?: return null
        val files = json.optJSONArray("files") ?: return null
        var chosen: JSONObject? = null
        for (i in 0 until files.length()) {
            val f = files.optJSONObject(i) ?: continue
            val name = f.optString("name").lowercase()
            if (name.isBlank()) continue
            if (!(name.endsWith(".mp3") || name.endsWith(".ogg") || name.endsWith(".flac"))) continue
            if (name.contains("_spectrogram") || name.contains("_sample")) continue
            val format = f.optString("format")
            if (format.contains("Spectrogram") || format.contains("Item Tile")) continue
            chosen = f
            if (format.contains("VBR MP3") || format == "MP3") break
        }
        val file = chosen ?: return null
        val duration = lengthMs(file.optString("length"))
        if (duration <= 0) return null
        val name = file.optString("name").split("/").joinToString("/") { enc(it) }
        return Hit(
            id = "archive:$identifier",
            title = title.ifBlank { identifier },
            artist = creator,
            album = "archive.org",
            artwork = "https://archive.org/services/img/${enc(identifier)}",
            durationMs = duration,
            previewUrl = "https://archive.org/download/${enc(identifier)}/$name",
            source = "archive",
            direct = true,
            pageUrl = "https://archive.org/details/${enc(identifier)}",
            notice = "Full-length free download from archive.org, published under Creative Commons or public domain."
        )
    }

    suspend fun lookupDeezer(id: String): Hit? = withContext(Dispatchers.IO) {
        val o = getJson("https://api.deezer.com/track/${enc(id)}") ?: return@withContext null
        if (o.has("error")) null else deezerHit(o)
    }

    suspend fun lookupItunes(id: String): Hit? = withContext(Dispatchers.IO) {
        val o = getJson("https://itunes.apple.com/lookup?id=${enc(id)}&entity=song") ?: return@withContext null
        val arr = o.optJSONArray("results") ?: return@withContext null
        if (arr.length() == 0) return@withContext null
        itunesHit(arr.getJSONObject(0))
    }

    suspend fun resolveLink(raw: String): ResolveResult = withContext(Dispatchers.IO) {
        val url = raw.trim()
        if (url.isBlank()) return@withContext ResolveResult(error = "Paste a link first.")

        val lower = url.lowercase()

        // Video / streaming pages: identify the real page and explain honestly
        // that only an official page (not a full audio file) is available.
        if (lower.contains("spotify.com") || lower.contains("spotify.link")) {
            val page = oembed(url, "spotify", "https://open.spotify.com/oembed?url=")
            return@withContext if (page != null) ResolveResult(hit = page)
            else ResolveResult(error = "That Spotify link could not be read. Check it, or paste a direct audio URL.")
        }
        if (lower.contains("youtube.com") || lower.contains("youtu.be") || lower.contains("music.youtube")) {
            val page = oembed(url, "youtube", "https://www.youtube.com/oembed?format=json&url=")
            return@withContext if (page != null) ResolveResult(hit = page)
            else ResolveResult(error = "That YouTube link could not be read. Check it, or paste a direct audio URL.")
        }
        if (lower.contains("soundcloud.com")) {
            val page = oembed(url, "soundcloud", "https://soundcloud.com/oembed?format=json&url=")
            return@withContext if (page != null) ResolveResult(hit = page)
            else ResolveResult(error = "That SoundCloud link could not be read. Check it, or paste a direct audio URL.")
        }

        val deezerMatch = Regex("deezer\\.com/(?:[a-z]{2}/)?track/(\\d+)").find(lower)
        if (deezerMatch != null) {
            val hit = lookupDeezer(deezerMatch.groupValues[1])
            return@withContext if (hit != null) ResolveResult(hit = hit)
            else ResolveResult(error = "This Deezer track could not be loaded.")
        }
        if (lower.contains("deezer.com")) {
            return@withContext ResolveResult(
                error = "Open a single Deezer track link (deezer.com/track/…). Albums and playlists are not expanded."
            )
        }

        if (lower.contains("music.apple.com") || lower.contains("itunes.apple.com")) {
            val id = Regex("[?&]i=(\\d+)").find(url)?.groupValues?.get(1)
                ?: Regex("/(\\d{6,})").find(url)?.groupValues?.get(1)
            if (id != null) {
                val hit = lookupItunes(id)
                if (hit != null) return@withContext ResolveResult(hit = hit)
            }
            return@withContext ResolveResult(error = "This Apple Music track could not be loaded.")
        }

        // Direct audio link
        val ext = listOf(".mp3", ".m4a", ".aac", ".wav", ".ogg", ".oga", ".flac", ".opus", ".webm")
        val looksAudio = ext.any { lower.substringBefore('?').endsWith(it) }
        if (looksAudio || lower.startsWith("http")) {
            val head = probe(url)
            if (head != null && (head.first.startsWith("audio") || looksAudio)) {
                val clean = url.substringAfterLast('/').substringBefore('?').ifBlank { "audio" }
                val title = clean.substringBeforeLast('.')
                    .replace('_', ' ').replace('-', ' ').trim()
                    .replaceFirstChar { if (it.isLowerCase()) it.titlecase() else it.toString() }
                return@withContext ResolveResult(
                    hit = Hit(
                        id = "link",
                        title = title.ifBlank { "Direct audio" },
                        artist = "Direct link",
                        source = "link",
                        previewUrl = url,
                        direct = true,
                        notice = "Direct audio file. It is downloaded and saved exactly as the server provides it."
                    )
                )
            }
            if (!lower.startsWith("http")) {
                return@withContext ResolveResult(error = "That link is not a direct audio file.")
            }
            val host = runCatching { java.net.URI(url).host }.getOrNull().orEmpty().ifBlank { "web page" }
            return@withContext ResolveResult(
                hit = Hit(
                    id = "web:$url",
                    title = host,
                    artist = "Web page",
                    source = "web",
                    notice = "This page does not expose an authorized audio file. Open the official page, " +
                        "or paste a direct audio link (MP3, M4A, OGG, FLAC…)."
                )
            )
        }

        ResolveResult(error = "Unsupported link. Use a direct audio URL or a Deezer / Apple Music track link.")
    }

    private fun oembed(pageUrl: String, source: String, endpoint: String): Hit? {
        val o = getJson(endpoint + enc(pageUrl)) ?: return null
        val title = o.optString("title").ifBlank { o.optString("html") }
        val author = o.optString("author_name")
        val thumb = o.optString("thumbnail_url")
        if (title.isBlank() && thumb.isBlank()) return null
        val notice = when (source) {
            "youtube" -> "YouTube does not offer an authorized full-track audio file. Open the official video, " +
                "or paste a direct audio link to save full-length audio."
            "spotify" -> "Spotify streams are protected and cannot be downloaded by MOZIKA 8. Open the track in " +
                "Spotify, or paste a direct audio link."
            else -> "Most SoundCloud tracks can only be played on SoundCloud. Open the official page, or paste a " +
                "direct audio link."
        }
        return Hit(
            id = "$source:$pageUrl",
            title = title,
            artist = author,
            artwork = thumb,
            source = source,
            pageUrl = pageUrl,
            notice = notice
        )
    }

    private fun probe(url: String): Pair<String, Long>? {
        try {
            val req = Request.Builder().url(url).header("User-Agent", UA).head().build()
            client.newCall(req).execute().use { r ->
                if (r.isSuccessful) {
                    val type = r.header("Content-Type").orEmpty().lowercase()
                    val len = r.header("Content-Length")?.toLongOrNull() ?: 0L
                    if (type.isNotBlank()) return type to len
                }
            }
        } catch (_: Exception) { }
        try {
            val req = Request.Builder().url(url)
                .header("User-Agent", UA)
                .header("Range", "bytes=0-0")
                .build()
            client.newCall(req).execute().use { r ->
                val type = r.header("Content-Type").orEmpty().lowercase()
                val len = r.header("Content-Range")?.substringAfterLast('/')?.toLongOrNull() ?: 0L
                if (type.isNotBlank()) return type to len
            }
        } catch (_: Exception) { }
        return null
    }

    fun enc(s: String): String = java.net.URLEncoder.encode(s, "UTF-8")
}
