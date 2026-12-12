package com.mozika8.app

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

data class Track(
    val id: String = UUID.randomUUID().toString(),
    val title: String,
    val artist: String = "",
    val album: String = "",
    val artwork: String = "",
    val uri: String,
    val durationMs: Long = 0L,
    val source: String = "local",
    val addedAt: Long = System.currentTimeMillis()
)

data class Playlist(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val trackIds: List<String> = emptyList(),
    val createdAt: Long = System.currentTimeMillis()
)

data class Prefs(
    val theme: String = "dark",
    val sort: String = "recent",
    val lastSync: Long = 0L
)

data class DownloadJob(
    val id: String = UUID.randomUUID().toString(),
    val title: String,
    val artist: String = "",
    val artwork: String = "",
    val url: String = "",
    val progress: Int = 0,
    val status: String = "queued", // queued | running | done | failed | cancelled
    val message: String = "",
    val trackId: String = ""
)

private fun JSONObject.str(key: String, def: String = "") = optString(key, def)
private fun JSONObject.lng(key: String, def: Long = 0L) = optLong(key, def)

object Store {
    private lateinit var dir: File
    private lateinit var file: File
    private val lock = Any()

    private val _tracks = MutableStateFlow<List<Track>>(emptyList())
    val tracks: StateFlow<List<Track>> = _tracks

    private val _favorites = MutableStateFlow<Set<String>>(emptySet())
    val favorites: StateFlow<Set<String>> = _favorites

    private val _history = MutableStateFlow<List<String>>(emptyList())
    val history: StateFlow<List<String>> = _history

    private val _playlists = MutableStateFlow<List<Playlist>>(emptyList())
    val playlists: StateFlow<List<Playlist>> = _playlists

    private val _prefs = MutableStateFlow(Prefs())
    val prefs: StateFlow<Prefs> = _prefs

    private var loaded = false

    fun init(context: Context) {
        if (loaded) return
        dir = File(context.filesDir, "library").apply { mkdirs() }
        file = File(dir, "state.json")
        load()
        loaded = true
    }

    private fun load() {
        if (!file.exists()) return
        runCatching {
            val root = JSONObject(file.readText())
            val list = mutableListOf<Track>()
            val arr = root.optJSONArray("tracks") ?: JSONArray()
            for (i in 0 until arr.length()) {
                val o = arr.getJSONObject(i)
                list.add(
                    Track(
                        id = o.str("id"),
                        title = o.str("title"),
                        artist = o.str("artist"),
                        album = o.str("album"),
                        artwork = o.str("artwork"),
                        uri = o.str("uri"),
                        durationMs = o.lng("durationMs"),
                        source = o.str("source", "local"),
                        addedAt = o.lng("addedAt", System.currentTimeMillis())
                    )
                )
            }
            _tracks.value = list.filter { it.id.isNotBlank() && it.uri.isNotBlank() }

            val favs = mutableSetOf<String>()
            val fa = root.optJSONArray("favorites") ?: JSONArray()
            for (i in 0 until fa.length()) favs.add(fa.getString(i))
            _favorites.value = favs

            val hist = mutableListOf<String>()
            val ha = root.optJSONArray("history") ?: JSONArray()
            for (i in 0 until ha.length()) hist.add(ha.getString(i))
            _history.value = hist

            val pls = mutableListOf<Playlist>()
            val pa = root.optJSONArray("playlists") ?: JSONArray()
            for (i in 0 until pa.length()) {
                val o = pa.getJSONObject(i)
                val ids = mutableListOf<String>()
                val ia = o.optJSONArray("trackIds") ?: JSONArray()
                for (j in 0 until ia.length()) ids.add(ia.getString(j))
                pls.add(Playlist(o.str("id"), o.str("name"), ids, o.lng("createdAt")))
            }
            _playlists.value = pls

            val p = root.optJSONObject("prefs")
            if (p != null) {
                _prefs.value = Prefs(
                    theme = p.str("theme", "dark"),
                    sort = p.str("sort", "recent"),
                    lastSync = p.lng("lastSync")
                )
            }
        }
    }

    fun save() {
        synchronized(lock) {
            runCatching {
                val root = JSONObject()
                val tracks = JSONArray()
                _tracks.value.forEach { t ->
                    tracks.put(
                        JSONObject()
                            .put("id", t.id)
                            .put("title", t.title)
                            .put("artist", t.artist)
                            .put("album", t.album)
                            .put("artwork", t.artwork)
                            .put("uri", t.uri)
                            .put("durationMs", t.durationMs)
                            .put("source", t.source)
                            .put("addedAt", t.addedAt)
                    )
                }
                root.put("tracks", tracks)
                root.put("favorites", JSONArray(_favorites.value.toList()))
                root.put("history", JSONArray(_history.value))

                val pls = JSONArray()
                _playlists.value.forEach { p ->
                    pls.put(
                        JSONObject()
                            .put("id", p.id)
                            .put("name", p.name)
                            .put("trackIds", JSONArray(p.trackIds))
                            .put("createdAt", p.createdAt)
                    )
                }
                root.put("playlists", pls)
                root.put(
                    "prefs",
                    JSONObject()
                        .put("theme", _prefs.value.theme)
                        .put("sort", _prefs.value.sort)
                        .put("lastSync", _prefs.value.lastSync)
                )
                val tmp = File(dir, "state.tmp")
                tmp.writeText(root.toString())
                if (file.exists()) file.delete()
                tmp.renameTo(file)
            }
        }
    }

    fun track(id: String?): Track? = _tracks.value.firstOrNull { it.id == id }

    fun addTrack(track: Track): Boolean {
        synchronized(lock) {
            if (_tracks.value.any { it.uri == track.uri }) return false
            _tracks.value = listOf(track) + _tracks.value
        }
        save()
        Cloud.markDirty()
        return true
    }

    fun updateTrack(track: Track) {
        _tracks.value = _tracks.value.map { if (it.id == track.id) track else it }
        save()
        Cloud.markDirty()
    }

    fun removeTrack(id: String) {
        _tracks.value = _tracks.value.filterNot { it.id == id }
        _favorites.value = _favorites.value - id
        _history.value = _history.value.filterNot { it == id }
        _playlists.value = _playlists.value.map {
            if (it.trackIds.contains(id)) it.copy(trackIds = it.trackIds - id) else it
        }
        save()
        Cloud.markDirty()
    }

    fun isFavorite(id: String) = _favorites.value.contains(id)

    fun toggleFavorite(id: String): Boolean {
        val now = !_favorites.value.contains(id)
        _favorites.value = if (now) _favorites.value + id else _favorites.value - id
        save()
        Cloud.markDirty()
        return now
    }

    fun touch(id: String) {
        if (id.startsWith("ext:")) return
        if (track(id) == null) return
        _history.value = (listOf(id) + _history.value.filterNot { it == id }).take(120)
        save()
    }

    fun createPlaylist(name: String): Playlist {
        val p = Playlist(name = name.trim().ifBlank { "New playlist" })
        _playlists.value = listOf(p) + _playlists.value
        save()
        Cloud.markDirty()
        return p
    }

    fun renamePlaylist(id: String, name: String) {
        _playlists.value = _playlists.value.map { if (it.id == id) it.copy(name = name.trim()) else it }
        save()
        Cloud.markDirty()
    }

    fun deletePlaylist(id: String) {
        _playlists.value = _playlists.value.filterNot { it.id == id }
        save()
        Cloud.markDirty()
    }

    fun addToPlaylist(playlistId: String, trackId: String): Boolean {
        var added = false
        _playlists.value = _playlists.value.map {
            if (it.id == playlistId && !it.trackIds.contains(trackId)) {
                added = true
                it.copy(trackIds = it.trackIds + trackId)
            } else it
        }
        if (added) {
            save()
            Cloud.markDirty()
        }
        return added
    }

    fun removeFromPlaylist(playlistId: String, trackId: String) {
        _playlists.value = _playlists.value.map {
            if (it.id == playlistId) it.copy(trackIds = it.trackIds - trackId) else it
        }
        save()
        Cloud.markDirty()
    }

    fun setTheme(theme: String) {
        _prefs.value = _prefs.value.copy(theme = theme)
        save()
        Cloud.markDirty()
    }

    fun markSynced() {
        _prefs.value = _prefs.value.copy(lastSync = System.currentTimeMillis())
        save()
    }

    fun exportJson(): JSONObject = JSONObject().apply {
        put("app", "MOZIKA 8")
        put("version", 1)
        val arr = JSONArray()
        _tracks.value.forEach { t ->
            arr.put(
                JSONObject()
                    .put("id", t.id).put("title", t.title).put("artist", t.artist)
                    .put("album", t.album).put("artwork", t.artwork).put("uri", t.uri)
                    .put("durationMs", t.durationMs).put("source", t.source)
                    .put("addedAt", t.addedAt)
            )
        }
        put("tracks", arr)
        put("favorites", JSONArray(_favorites.value.toList()))
        put("history", JSONArray(_history.value))
        val pls = JSONArray()
        _playlists.value.forEach { put0(pls, it) }
        put("playlists", pls)
        put("prefs", JSONObject().put("theme", _prefs.value.theme).put("sort", _prefs.value.sort))
    }

    private fun put0(arr: JSONArray, p: Playlist) {
        arr.put(
            JSONObject()
                .put("id", p.id).put("name", p.name)
                .put("trackIds", JSONArray(p.trackIds)).put("createdAt", p.createdAt)
        )
    }

    /** Merge a cloud payload into local state. Local audio files are never uploaded. */
    fun mergeJson(root: JSONObject) {
        val incomingTracks = mutableListOf<Track>()
        val arr = root.optJSONArray("tracks") ?: JSONArray()
        for (i in 0 until arr.length()) {
            val o = arr.getJSONObject(i)
            incomingTracks.add(
                Track(
                    id = o.str("id"),
                    title = o.str("title"),
                    artist = o.str("artist"),
                    album = o.str("album"),
                    artwork = o.str("artwork"),
                    uri = o.str("uri"),
                    durationMs = o.lng("durationMs"),
                    source = o.str("source", "download"),
                    addedAt = o.lng("addedAt")
                )
            )
        }
        val byId = _tracks.value.associateBy { it.id }.toMutableMap()
        incomingTracks.forEach { t -> if (t.id.isNotBlank() && !byId.containsKey(t.id)) byId[t.id] = t }
        _tracks.value = byId.values.sortedByDescending { it.addedAt }

        val favs = mutableSetOf<String>()
        val fa = root.optJSONArray("favorites") ?: JSONArray()
        for (i in 0 until fa.length()) favs.add(fa.getString(i))
        _favorites.value = _favorites.value + favs

        val pls = _playlists.value.associateBy { it.id }.toMutableMap()
        val pa = root.optJSONArray("playlists") ?: JSONArray()
        for (i in 0 until pa.length()) {
            val o = pa.getJSONObject(i)
            val ids = mutableListOf<String>()
            val ia = o.optJSONArray("trackIds") ?: JSONArray()
            for (j in 0 until ia.length()) ids.add(ia.getString(j))
            val inc = Playlist(o.str("id"), o.str("name"), ids, o.lng("createdAt"))
            if (inc.id.isNotBlank() && !pls.containsKey(inc.id)) pls[inc.id] = inc
        }
        _playlists.value = pls.values.sortedByDescending { it.createdAt }
        save()
    }

    fun storageBytes(): Long {
        var total = 0L
        _tracks.value.forEach { t ->
            val u = t.uri
            total += try {
                when {
                    u.startsWith("file://") -> File(u.removePrefix("file://")).length()
                    else -> 0L
                }
            } catch (e: Exception) {
                0L
            }
        }
        return total
    }
}
