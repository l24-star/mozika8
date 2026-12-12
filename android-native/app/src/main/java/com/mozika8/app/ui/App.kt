package com.mozika8.app.ui

import android.content.Intent
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AccessTime
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.ArrowBack
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Cloud
import androidx.compose.material.icons.rounded.CloudDone
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.ErrorOutline
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.FileDownload
import androidx.compose.material.icons.rounded.FolderOpen
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.LibraryMusic
import androidx.compose.material.icons.rounded.Link
import androidx.compose.material.icons.rounded.Logout
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.OpenInNew
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.PlaylistAdd
import androidx.compose.material.icons.rounded.PlaylistPlay
import androidx.compose.material.icons.rounded.QueueMusic
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Repeat
import androidx.compose.material.icons.rounded.RepeatOne
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material.icons.rounded.SkipPrevious
import androidx.compose.material.icons.rounded.Sync
import androidx.compose.material.icons.rounded.Verified
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Divider
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Tab
import androidx.compose.material3.TabRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.mozika8.app.Api
import com.mozika8.app.Cloud
import com.mozika8.app.Config
import com.mozika8.app.DownloadJob
import com.mozika8.app.Downloads
import com.mozika8.app.Hit
import com.mozika8.app.Play
import com.mozika8.app.PlayerUiState
import com.mozika8.app.Playlist
import com.mozika8.app.Store
import com.mozika8.app.Track
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
fun MozikaApp() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val snackbar = remember { SnackbarHostState() }

    val tracks by Store.tracks.collectAsState()
    val favorites by Store.favorites.collectAsState()
    val playlists by Store.playlists.collectAsState()
    val history by Store.history.collectAsState()
    val prefs by Store.prefs.collectAsState()
    val player by Play.state.collectAsState()
    val downloads by Downloads.jobs.collectAsState()
    val user by Cloud.user.collectAsState()
    val cloudBusy by Cloud.busy.collectAsState()
    val cloudStatus by Cloud.status.collectAsState()

    var tab by rememberSaveable { mutableStateOf("library") }
    var playerOpen by rememberSaveable { mutableStateOf(false) }
    var openPlaylistId by rememberSaveable { mutableStateOf<String?>(null) }
    var filter by rememberSaveable { mutableStateOf("all") }

    var query by rememberSaveable { mutableStateOf("") }
    var searching by remember { mutableStateOf(false) }
    var hits by remember { mutableStateOf<List<Hit>>(emptyList()) }
    var searchError by remember { mutableStateOf("") }
    var searchTab by rememberSaveable { mutableStateOf(0) }
    var linkText by rememberSaveable { mutableStateOf("") }
    var resolving by remember { mutableStateOf(false) }
    var resolved by remember { mutableStateOf<Hit?>(null) }
    var resolveError by remember { mutableStateOf("") }

    var trackMenu by remember { mutableStateOf<Track?>(null) }
    var playlistPicker by remember { mutableStateOf<Track?>(null) }
    var newPlaylistOpen by remember { mutableStateOf(false) }
    var renamePlaylistId by remember { mutableStateOf<String?>(null) }
    var deletePlaylistId by remember { mutableStateOf<String?>(null) }
    var deleteTrackId by remember { mutableStateOf<String?>(null) }

    fun notify(message: String) {
        scope.launch { snackbar.showSnackbar(message) }
    }

    val picker = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenMultipleDocuments()
    ) { uris ->
        if (uris.isNullOrEmpty()) return@rememberLauncherForActivityResult
        scope.launch {
            notify("Importing ${uris.size} file(s)…")
            val added = withContext(Dispatchers.IO) { Downloads.importLocal(context, uris) }
            notify(
                if (added > 0) "Added $added track(s) to your library"
                else "Those files are already in your library"
            )
        }
    }

    BackHandler(enabled = playerOpen || openPlaylistId != null || tab != "library") {
        when {
            playerOpen -> playerOpen = false
            openPlaylistId != null -> openPlaylistId = null
            else -> tab = "library"
        }
    }

    val visibleTracks: List<Track> = when (filter) {
        "favorites" -> tracks.filter { favorites.contains(it.id) }
        "recent" -> history.mapNotNull { id -> tracks.firstOrNull { it.id == id } }
        else -> tracks
    }

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        snackbarHost = { SnackbarHost(snackbar) },
        bottomBar = {
            Column {
                if (player.hasItem && !playerOpen) {
                    MiniPlayer(
                        state = player,
                        onOpen = { playerOpen = true },
                        onToggle = { Play.toggle() },
                        onNext = { Play.next() }
                    )
                }
                NavigationBar(containerColor = MaterialTheme.colorScheme.surface) {
                    NavItem("library", "Library", Icons.Rounded.LibraryMusic, tab) { tab = it }
                    NavItem("search", "Search", Icons.Rounded.Search, tab) { tab = it }
                    NavItem("downloads", "Downloads", Icons.Rounded.FileDownload, tab) { tab = it }
                    NavItem("playlists", "Playlists", Icons.Rounded.QueueMusic, tab) { tab = it }
                    NavItem("settings", "Settings", Icons.Rounded.Settings, tab) { tab = it }
                }
            }
        }
    ) { inner ->
        Box(Modifier.fillMaxSize().padding(inner)) {
            when {
                playerOpen -> PlayerScreen(
                    state = player,
                    onClose = { playerOpen = false },
                    onFavorite = {
                        Store.track(player.mediaId)?.let {
                            val on = Store.toggleFavorite(it.id)
                            notify(if (on) "Added to favorites" else "Removed from favorites")
                        }
                    },
                    onAddToPlaylist = {
                        Store.track(player.mediaId)?.let { playlistPicker = it }
                    }
                )

                openPlaylistId != null -> {
                    val playlist = playlists.firstOrNull { it.id == openPlaylistId }
                    if (playlist == null) {
                        openPlaylistId = null
                    } else {
                        PlaylistDetail(
                            playlist = playlist,
                            tracks = tracks,
                            onBack = { openPlaylistId = null },
                            onPlayAll = {
                                val list = playlist.trackIds.mapNotNull { id -> tracks.firstOrNull { it.id == id } }
                                if (list.isEmpty()) notify("This playlist is empty") else {
                                    Play.playTracks(list, 0)
                                    notify("Playing ${playlist.name}")
                                }
                            },
                            onTrack = { list, index -> Play.playTracks(list, index) },
                            onRemove = { track ->
                                Store.removeFromPlaylist(playlist.id, track.id)
                                notify("Removed from playlist")
                            },
                            onRename = { renamePlaylistId = playlist.id },
                            onDelete = { deletePlaylistId = playlist.id }
                        )
                    }
                }

                tab == "library" -> LibraryScreen(
                    tracks = visibleTracks,
                    totalCount = tracks.size,
                    favoriteCount = favorites.size,
                    playlistCount = playlists.size,
                    filter = filter,
                    currentId = player.mediaId,
                    favorites = favorites,
                    onFilter = { filter = it },
                    onImport = { picker.launch(arrayOf("audio/*")) },
                    onPlayAll = {
                        if (visibleTracks.isEmpty()) notify("Nothing to play yet")
                        else Play.playTracks(visibleTracks, 0)
                    },
                    onShuffle = {
                        if (visibleTracks.isNotEmpty()) {
                            Play.playTracks(visibleTracks, 0)
                            if (!player.shuffle) Play.toggleShuffle()
                            notify("Shuffle on")
                        }
                    },
                    onTrack = { list, index -> Play.playTracks(list, index) },
                    onFavorite = { Store.toggleFavorite(it.id) },
                    onMore = { trackMenu = it }
                )

                tab == "search" -> SearchScreen(
                    query = query,
                    onQuery = { query = it },
                    searching = searching,
                    hits = hits,
                    error = searchError,
                    searchTab = searchTab,
                    onSearchTab = { searchTab = it },
                    onSearch = {
                        if (query.isBlank()) return@SearchScreen
                        scope.launch {
                            searching = true
                            searchError = ""
                            val result = Api.search(query)
                            hits = result
                            searching = false
                            if (result.isEmpty()) searchError = "No results for “$query”."
                        }
                    },
                    linkText = linkText,
                    onLinkText = { linkText = it },
                    resolving = resolving,
                    resolved = resolved,
                    resolveError = resolveError,
                    onResolve = {
                        if (linkText.isBlank()) return@SearchScreen
                        scope.launch {
                            resolving = true
                            resolveError = ""
                            resolved = null
                            val r = Api.resolveLink(linkText)
                            resolved = r.hit
                            resolveError = r.error
                            resolving = false
                        }
                    },
                    onPreview = { hit ->
                        if (!hit.canPlay) notify(
                            hit.notice.ifBlank { "No preview for this result" }
                        )
                        else Play.playExternal(hit.id, hit.title, hit.artist, hit.artwork, hit.previewUrl)
                    },
                    onSave = { hit ->
                        if (!hit.canSave) notify(
                            hit.notice.ifBlank { "This result has no authorized audio file to save" }
                        )
                        else {
                            Downloads.enqueue(hit, hit.previewUrl)
                            tab = "downloads"
                            notify(if (hit.isPreview) "Saving the 30-second preview" else "Download started")
                        }
                    }
                )

                tab == "downloads" -> DownloadsScreen(
                    jobs = downloads,
                    onClear = {
                        Downloads.clearFinished()
                        notify("Finished downloads cleared")
                    },
                    onCancel = { Downloads.cancel(it) },
                    onPlay = { trackId ->
                        Store.track(trackId)?.let { t ->
                            Play.playTracks(listOf(t), 0)
                            playerOpen = true
                        }
                    }
                )

                tab == "playlists" -> PlaylistsScreen(
                    playlists = playlists,
                    tracks = tracks,
                    onCreate = { newPlaylistOpen = true },
                    onOpen = { openPlaylistId = it.id }
                )

                else -> SettingsScreen(
                    userEmail = user?.email,
                    userName = user?.name.orEmpty(),
                    cloudConfigured = Cloud.configured,
                    cloudBusy = cloudBusy,
                    cloudStatus = cloudStatus,
                    theme = prefs.theme,
                    trackCount = tracks.size,
                    playlistCount = playlists.size,
                    storage = Store.storageBytes(),
                    onTheme = { Store.setTheme(it) },
                    onSignIn = { Cloud.signIn(context) },
                    onSignOut = { Cloud.signOut() },
                    onSync = { Cloud.requestSync() },
                    onClearHistory = {
                        notify("Library unchanged")
                    },
                    onSite = {
                        runCatching {
                            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(Config.SITE_URL)))
                        }
                    }
                )
            }
        }
    }

    /* ---------------- dialogs ---------------- */

    trackMenu?.let { track ->
        AlertDialog(
            onDismissRequest = { trackMenu = null },
            title = {
                Text(track.title, maxLines = 1, overflow = TextOverflow.Ellipsis)
            },
            text = {
                Column {
                    DialogAction(Icons.Rounded.PlayArrow, "Play") {
                        Play.playTracks(listOf(track), 0)
                        trackMenu = null
                    }
                    DialogAction(Icons.Rounded.PlaylistAdd, "Add to playlist") {
                        playlistPicker = track
                        trackMenu = null
                    }
                    DialogAction(
                        if (favorites.contains(track.id)) Icons.Rounded.Favorite else Icons.Rounded.PlaylistPlay,
                        if (favorites.contains(track.id)) "Remove from favorites" else "Add to favorites"
                    ) {
                        Store.toggleFavorite(track.id)
                        trackMenu = null
                    }
                    DialogAction(Icons.Rounded.Delete, "Remove from library") {
                        deleteTrackId = track.id
                        trackMenu = null
                    }
                }
            },
            confirmButton = {}
        )
    }

    playlistPicker?.let { track ->
        AlertDialog(
            onDismissRequest = { playlistPicker = null },
            title = { Text("Add to playlist") },
            text = {
                Column {
                    if (playlists.isEmpty()) {
                        Text(
                            "No playlists yet. Create one to organize your music.",
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                        Spacer(Modifier.height(10.dp))
                        TextButton(onClick = {
                            playlistPicker = null
                            newPlaylistOpen = true
                        }) { Text("Create a playlist") }
                    } else {
                        playlists.forEach { p ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        val added = Store.addToPlaylist(p.id, track.id)
                                        notify(if (added) "Added to ${p.name}" else "Already in ${p.name}")
                                        playlistPicker = null
                                    }
                                    .padding(vertical = 11.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(
                                    Icons.Rounded.QueueMusic,
                                    contentDescription = null,
                                    tint = BrandRed
                                )
                                Spacer(Modifier.width(12.dp))
                                Column(Modifier.weight(1f)) {
                                    Text(p.name, style = MaterialTheme.typography.titleSmall)
                                    Text(
                                        "${p.trackIds.size} track(s)",
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant
                                    )
                                }
                            }
                        }
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { playlistPicker = null }) { Text("Close") }
            }
        )
    }

    if (newPlaylistOpen) {
        var name by remember { mutableStateOf("") }
        AlertDialog(
            onDismissRequest = { newPlaylistOpen = false },
            title = { Text("New playlist") },
            text = {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    singleLine = true,
                    label = { Text("Playlist name") },
                    modifier = Modifier.fillMaxWidth()
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    if (name.trim().isNotBlank()) {
                        Store.createPlaylist(name)
                        notify("Playlist created")
                    }
                    newPlaylistOpen = false
                }) { Text("Create") }
            },
            dismissButton = {
                TextButton(onClick = { newPlaylistOpen = false }) { Text("Cancel") }
            }
        )
    }

    renamePlaylistId?.let { id ->
        val playlist = playlists.firstOrNull { it.id == id }
        var name by remember(id) { mutableStateOf(playlist?.name.orEmpty()) }
        AlertDialog(
            onDismissRequest = { renamePlaylistId = null },
            title = { Text("Rename playlist") },
            text = {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    singleLine = true,
                    label = { Text("Playlist name") },
                    modifier = Modifier.fillMaxWidth()
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    if (name.trim().isNotBlank()) Store.renamePlaylist(id, name)
                    renamePlaylistId = null
                }) { Text("Save") }
            },
            dismissButton = {
                TextButton(onClick = { renamePlaylistId = null }) { Text("Cancel") }
            }
        )
    }

    deletePlaylistId?.let { id ->
        val playlist = playlists.firstOrNull { it.id == id }
        AlertDialog(
            onDismissRequest = { deletePlaylistId = null },
            title = { Text("Delete playlist?") },
            text = {
                Text("“${playlist?.name.orEmpty()}” will be removed. Your audio files stay on this device.")
            },
            confirmButton = {
                TextButton(onClick = {
                    Store.deletePlaylist(id)
                    if (openPlaylistId == id) openPlaylistId = null
                    deletePlaylistId = null
                    notify("Playlist deleted")
                }) { Text("Delete") }
            },
            dismissButton = {
                TextButton(onClick = { deletePlaylistId = null }) { Text("Cancel") }
            }
        )
    }

    deleteTrackId?.let { id ->
        AlertDialog(
            onDismissRequest = { deleteTrackId = null },
            title = { Text("Remove from library?") },
            text = { Text("The track is removed from MOZIKA 8. The audio file stays on your device.") },
            confirmButton = {
                TextButton(onClick = {
                    Store.removeTrack(id)
                    deleteTrackId = null
                    notify("Removed from library")
                }) { Text("Remove") }
            },
            dismissButton = {
                TextButton(onClick = { deleteTrackId = null }) { Text("Cancel") }
            }
        )
    }
}

@Composable
private fun RowScope.NavItem(
    key: String,
    label: String,
    icon: ImageVector,
    current: String,
    onSelect: (String) -> Unit
) {
    NavigationBarItem(
        selected = current == key,
        onClick = { onSelect(key) },
        icon = { Icon(icon, contentDescription = label) },
        label = { Text(label, style = MaterialTheme.typography.labelSmall, maxLines = 1) }
    )
}

@Composable
private fun DialogAction(icon: ImageVector, label: String, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(icon, contentDescription = null, tint = BrandRed)
        Spacer(Modifier.width(14.dp))
        Text(label, style = MaterialTheme.typography.bodyLarge)
    }
}

/* =========================== Library =========================== */

@Composable
private fun LibraryScreen(
    tracks: List<Track>,
    totalCount: Int,
    favoriteCount: Int,
    playlistCount: Int,
    filter: String,
    currentId: String,
    favorites: Set<String>,
    onFilter: (String) -> Unit,
    onImport: () -> Unit,
    onPlayAll: () -> Unit,
    onShuffle: () -> Unit,
    onTrack: (List<Track>, Int) -> Unit,
    onFavorite: (Track) -> Unit,
    onMore: (Track) -> Unit
) {
    LazyColumn(Modifier.fillMaxSize()) {
        item {
            BrandHeader("MOZIKA 8", "Your library, on every device")
        }
        item {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 6.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                StatCard(totalCount.toString(), "TRACKS", Modifier.weight(1f))
                StatCard(playlistCount.toString(), "PLAYLISTS", Modifier.weight(1f))
                StatCard(favoriteCount.toString(), "FAVORITES", Modifier.weight(1f))
            }
        }
        item {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 10.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Button(onClick = onImport, modifier = Modifier.weight(1f)) {
                    Icon(Icons.Rounded.Add, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("Import audio")
                }
                FilledTonalButton(onClick = onPlayAll) {
                    Icon(Icons.Rounded.PlayArrow, contentDescription = null, modifier = Modifier.size(20.dp))
                    Spacer(Modifier.width(4.dp))
                    Text("Play")
                }
                OutlinedButton(onClick = onShuffle) {
                    Icon(Icons.Rounded.Shuffle, contentDescription = null, modifier = Modifier.size(18.dp))
                }
            }
        }
        item {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 4.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                FilterChip(
                    selected = filter == "all",
                    onClick = { onFilter("all") },
                    label = { Text("All") }
                )
                FilterChip(
                    selected = filter == "favorites",
                    onClick = { onFilter("favorites") },
                    label = { Text("Favorites") }
                )
                FilterChip(
                    selected = filter == "recent",
                    onClick = { onFilter("recent") },
                    label = { Text("Recently played") }
                )
            }
        }
        if (tracks.isEmpty()) {
            item {
                EmptyState(
                    icon = Icons.Rounded.LibraryMusic,
                    title = if (filter == "favorites") "No favorites yet" else "Your library is empty",
                    body = if (filter == "favorites")
                        "Tap the heart on any track to keep it here."
                    else
                        "Import audio files from this device, or download official previews from Search.",
                    actionLabel = if (filter == "all") "Import audio" else null,
                    onAction = if (filter == "all") onImport else null
                )
            }
        } else {
            item { SectionTitle(if (filter == "favorites") "FAVORITES" else "TRACKS") }
            itemsIndexedCompat(tracks) { index, track ->
                TrackRow(
                    track = track,
                    isFavorite = favorites.contains(track.id),
                    isCurrent = currentId == track.id,
                    onClick = { onTrack(tracks, index) },
                    onFavorite = { onFavorite(track) },
                    onMore = { onMore(track) }
                )
            }
        }
        item { Spacer(Modifier.height(14.dp)) }
    }
}

/* =========================== Search =========================== */

@Composable
private fun SearchScreen(
    query: String,
    onQuery: (String) -> Unit,
    searching: Boolean,
    hits: List<Hit>,
    error: String,
    searchTab: Int,
    onSearchTab: (Int) -> Unit,
    onSearch: () -> Unit,
    linkText: String,
    onLinkText: (String) -> Unit,
    resolving: Boolean,
    resolved: Hit?,
    resolveError: String,
    onResolve: () -> Unit,
    onPreview: (Hit) -> Unit,
    onSave: (Hit) -> Unit
) {
    Column(Modifier.fillMaxSize()) {
        BrandHeader("Search", "Find music and official previews")
        TabRow(
            selectedTabIndex = searchTab,
            containerColor = Color.Transparent,
            contentColor = BrandRed
        ) {
            Tab(selected = searchTab == 0, onClick = { onSearchTab(0) }, text = { Text("Catalog") })
            Tab(selected = searchTab == 1, onClick = { onSearchTab(1) }, text = { Text("Paste a link") })
        }

        if (searchTab == 0) {
            Column(Modifier.weight(1f)) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    OutlinedTextField(
                        value = query,
                        onValueChange = onQuery,
                        modifier = Modifier.weight(1f),
                        singleLine = true,
                        placeholder = { Text("Song, artist, album…") },
                        leadingIcon = { Icon(Icons.Rounded.Search, contentDescription = null) },
                        shape = RoundedCornerShape(16.dp),
                        keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(
                            imeAction = ImeAction.Search
                        ),
                        keyboardActions = androidx.compose.foundation.text.KeyboardActions(
                            onSearch = { onSearch() }
                        )
                    )
                    Spacer(Modifier.width(8.dp))
                    IconButton(onClick = onSearch) {
                        Icon(Icons.Rounded.Search, contentDescription = "Search", tint = BrandRed)
                    }
                }
                if (searching) {
                    LinearProgressIndicator(
                        modifier = Modifier.fillMaxWidth(),
                        color = BrandRed,
                        trackColor = Color.Transparent
                    )
                }
                LazyColumn(Modifier.weight(1f)) {
                    if (hits.isEmpty() && !searching) {
                        item {
                            EmptyState(
                                icon = Icons.Rounded.MusicNote,
                                title = "Search a world of music",
                                body = "Results include official 30-second previews you can play and save. Full commercial tracks from streaming services are not downloaded."
                            )
                        }
                    }
                    if (error.isNotBlank()) {
                        item {
                            Text(
                                error,
                                color = MaterialTheme.colorScheme.error,
                                style = MaterialTheme.typography.bodyMedium,
                                modifier = Modifier.padding(horizontal = 20.dp, vertical = 10.dp)
                            )
                        }
                    }
                    itemsIndexedCompat(hits) { _, hit ->
                        HitRow(
                            hit = hit,
                            onPreview = { onPreview(hit) },
                            onSave = { onSave(hit) }
                        )
                    }
                    item { Spacer(Modifier.height(16.dp)) }
                }
            }
        } else {
            Column(Modifier.weight(1f)) {
                Column(Modifier.padding(16.dp)) {
                    OutlinedTextField(
                        value = linkText,
                        onValueChange = onLinkText,
                        modifier = Modifier.fillMaxWidth(),
                        minLines = 2,
                        placeholder = { Text("https://… direct audio · Deezer track · Apple Music track") },
                        leadingIcon = { Icon(Icons.Rounded.Link, contentDescription = null) },
                        shape = RoundedCornerShape(16.dp)
                    )
                    Spacer(Modifier.height(10.dp))
                    Button(
                        onClick = onResolve,
                        modifier = Modifier.fillMaxWidth(),
                        enabled = !resolving
                    ) {
                        if (resolving) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(18.dp),
                                strokeWidth = 2.dp,
                                color = MaterialTheme.colorScheme.onPrimary
                            )
                            Spacer(Modifier.width(10.dp))
                            Text("Resolving…")
                        } else {
                            Icon(Icons.Rounded.Link, contentDescription = null, modifier = Modifier.size(18.dp))
                            Spacer(Modifier.width(8.dp))
                            Text("Resolve link")
                        }
                    }
                    Spacer(Modifier.height(8.dp))
                    Text(
                        "MOZIKA 8 saves direct audio links and official 30-second previews. DRM-protected catalogs (Spotify, YouTube Music, Apple Music full tracks) cannot be downloaded.",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }

                if (resolveError.isNotBlank()) {
                    Card(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp),
                        colors = CardDefaults.cardColors(
                            containerColor = MaterialTheme.colorScheme.errorContainer
                        )
                    ) {
                        Text(
                            resolveError,
                            modifier = Modifier.padding(14.dp),
                            color = MaterialTheme.colorScheme.onErrorContainer,
                            style = MaterialTheme.typography.bodyMedium
                        )
                    }
                }

                val context = LocalContext.current
                resolved?.let { hit ->
                    LazyColumn(Modifier.weight(1f)) {
                        item {
                            Card(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(16.dp),
                                colors = CardDefaults.cardColors(
                                    containerColor = MaterialTheme.colorScheme.surfaceVariant
                                )
                            ) {
                                Column(Modifier.padding(16.dp)) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Artwork(hit.artwork, 66.dp, 16.dp)
                                        Spacer(Modifier.width(14.dp))
                                        Column(Modifier.weight(1f)) {
                                            Text(
                                                hit.title,
                                                style = MaterialTheme.typography.titleMedium,
                                                maxLines = 2,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                            Text(
                                                listOf(hit.artist, hit.album, hit.timeText)
                                                    .filter { it.isNotBlank() }
                                                    .joinToString(" · "),
                                                style = MaterialTheme.typography.bodySmall,
                                                color = MaterialTheme.colorScheme.onSurfaceVariant
                                            )
                                            if (hit.direct) {
                                                Spacer(Modifier.height(4.dp))
                                                Row(verticalAlignment = Alignment.CenterVertically) {
                                                    Icon(
                                                        Icons.Rounded.Verified,
                                                        contentDescription = null,
                                                        tint = BrandCyan,
                                                        modifier = Modifier.size(14.dp)
                                                    )
                                                    Spacer(Modifier.width(4.dp))
                                                    Text(
                                                        "Direct audio file",
                                                        style = MaterialTheme.typography.labelSmall,
                                                        color = BrandCyan
                                                    )
                                                }
                                            } else if (hit.isPreview) {
                                                Spacer(Modifier.height(4.dp))
                                                Text(
                                                    "Official 30-second preview" +
                                                        if (hit.fullText.isNotBlank()) " · full track ${hit.fullText}" else "",
                                                    style = MaterialTheme.typography.labelSmall,
                                                    color = BrandCyan
                                                )
                                            }
                                        }
                                    }
                                    if (hit.notice.isNotBlank()) {
                                        Spacer(Modifier.height(10.dp))
                                        Text(
                                            hit.notice,
                                            style = MaterialTheme.typography.bodySmall,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant
                                        )
                                    }
                                    Spacer(Modifier.height(14.dp))
                                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                        if (hit.canSave) {
                                            Button(
                                                onClick = { onSave(hit) },
                                                modifier = Modifier.weight(1f)
                                            ) {
                                                Icon(
                                                    Icons.Rounded.Download,
                                                    contentDescription = null,
                                                    modifier = Modifier.size(18.dp)
                                                )
                                                Spacer(Modifier.width(6.dp))
                                                Text(if (hit.isPreview) "Save preview" else "Download")
                                            }
                                        }
                                        if (hit.canPlay) {
                                            OutlinedButton(
                                                onClick = { onPreview(hit) },
                                                modifier = Modifier.weight(1f)
                                            ) {
                                                Icon(
                                                    Icons.Rounded.PlayArrow,
                                                    contentDescription = null,
                                                    modifier = Modifier.size(18.dp)
                                                )
                                                Spacer(Modifier.width(6.dp))
                                                Text(if (hit.isPreview) "Play preview" else "Play")
                                            }
                                        }
                                        if (!hit.canSave && hit.pageUrl.isNotBlank()) {
                                            OutlinedButton(
                                                onClick = {
                                                    runCatching {
                                                        context.startActivity(
                                                            Intent(Intent.ACTION_VIEW, Uri.parse(hit.pageUrl))
                                                        )
                                                    }
                                                },
                                                modifier = Modifier.weight(1f)
                                            ) {
                                                Icon(
                                                    Icons.Rounded.Link,
                                                    contentDescription = null,
                                                    modifier = Modifier.size(18.dp)
                                                )
                                                Spacer(Modifier.width(6.dp))
                                                Text("Open page")
                                            }
                                        }
                                    }
                                    if (!hit.canSave && hit.notice.isBlank()) {
                                        Text(
                                            "No authorized audio file is available for this link.",
                                            style = MaterialTheme.typography.bodySmall,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/* =========================== Downloads =========================== */

@Composable
private fun DownloadsScreen(
    jobs: List<DownloadJob>,
    onClear: () -> Unit,
    onCancel: (String) -> Unit,
    onPlay: (String) -> Unit
) {
    Column(Modifier.fillMaxSize()) {
        BrandHeader("Downloads", "Saved to Music/MOZIKA 8") {
            if (jobs.any { it.status == "done" }) {
                IconButton(onClick = onClear) {
                    Icon(Icons.Rounded.Delete, contentDescription = "Clear finished")
                }
            }
        }
        if (jobs.isEmpty()) {
            EmptyState(
                icon = Icons.Rounded.FileDownload,
                title = "No downloads yet",
                body = "Save an official preview or a direct audio link from the Search tab. Files are stored in your Music folder."
            )
        } else {
            LazyColumn(Modifier.fillMaxSize()) {
                itemsIndexedCompat(jobs) { _, job ->
                    DownloadRow(job, onCancel, onPlay)
                }
                item { Spacer(Modifier.height(16.dp)) }
            }
        }
    }
}

@Composable
private fun DownloadRow(job: DownloadJob, onCancel: (String) -> Unit, onPlay: (String) -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Artwork(job.artwork, 50.dp, 13.dp)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(job.title, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(
                listOf(job.artist, job.message).filter { it.isNotBlank() }.joinToString(" · "),
                style = MaterialTheme.typography.bodySmall,
                color = if (job.status == "failed") MaterialTheme.colorScheme.error
                else MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            if (job.status == "running" || job.status == "queued") {
                Spacer(Modifier.height(6.dp))
                LinearProgressIndicator(
                    progress = { job.progress / 100f },
                    modifier = Modifier.fillMaxWidth().height(4.dp).clip(RoundedCornerShape(2.dp)),
                    color = BrandRed,
                    trackColor = MaterialTheme.colorScheme.outlineVariant
                )
            }
        }
        when (job.status) {
            "done" -> IconButton(onClick = { onPlay(job.trackId) }) {
                Icon(Icons.Rounded.PlayArrow, contentDescription = "Play", tint = BrandRed)
            }
            "failed" -> Icon(
                Icons.Rounded.ErrorOutline,
                contentDescription = "Failed",
                tint = MaterialTheme.colorScheme.error
            )
            "cancelled" -> Icon(
                Icons.Rounded.Close,
                contentDescription = "Cancelled",
                tint = MaterialTheme.colorScheme.onSurfaceVariant
            )
            else -> Row(verticalAlignment = Alignment.CenterVertically) {
                CircularProgressIndicator(
                    modifier = Modifier.size(22.dp),
                    strokeWidth = 2.5.dp,
                    color = BrandRed
                )
                IconButton(onClick = { onCancel(job.id) }) {
                    Icon(
                        Icons.Rounded.Close,
                        contentDescription = "Cancel download",
                        tint = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
        }
    }
}

/* =========================== Playlists =========================== */

@Composable
private fun PlaylistsScreen(
    playlists: List<Playlist>,
    tracks: List<Track>,
    onCreate: () -> Unit,
    onOpen: (Playlist) -> Unit
) {
    Column(Modifier.fillMaxSize()) {
        BrandHeader("Playlists", "${playlists.size} collection(s)") {
            IconButton(onClick = onCreate) {
                Icon(Icons.Rounded.Add, contentDescription = "New playlist", tint = BrandRed)
            }
        }
        if (playlists.isEmpty()) {
            EmptyState(
                icon = Icons.Rounded.QueueMusic,
                title = "Build your first playlist",
                body = "Group favorites, albums and moods into collections that follow you to every device.",
                actionLabel = "Create playlist",
                onAction = onCreate
            )
        } else {
            LazyColumn(Modifier.fillMaxSize()) {
                itemsIndexedCompat(playlists) { _, playlist ->
                    val firstArt = playlist.trackIds.firstNotNullOfOrNull { id ->
                        tracks.firstOrNull { it.id == id }?.artwork
                    }
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onOpen(playlist) }
                            .padding(horizontal = 16.dp, vertical = 9.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        if (!firstArt.isNullOrBlank()) {
                            Artwork(firstArt, 56.dp, 16.dp)
                        } else {
                            Box(
                                modifier = Modifier
                                    .size(56.dp)
                                    .clip(RoundedCornerShape(16.dp))
                                    .background(
                                        Brush.linearGradient(listOf(BrandRed, BrandRedDark))
                                    ),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    Icons.Rounded.QueueMusic,
                                    contentDescription = null,
                                    tint = Color.White
                                )
                            }
                        }
                        Spacer(Modifier.width(14.dp))
                        Column(Modifier.weight(1f)) {
                            Text(playlist.name, style = MaterialTheme.typography.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(
                                "${playlist.trackIds.size} track(s)",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                        Icon(
                            Icons.Rounded.ExpandMore,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.size(20.dp)
                        )
                    }
                }
                item { Spacer(Modifier.height(16.dp)) }
            }
        }
    }
}

@Composable
private fun PlaylistDetail(
    playlist: Playlist,
    tracks: List<Track>,
    onBack: () -> Unit,
    onPlayAll: () -> Unit,
    onTrack: (List<Track>, Int) -> Unit,
    onRemove: (Track) -> Unit,
    onRename: () -> Unit,
    onDelete: () -> Unit
) {
    val items = playlist.trackIds.mapNotNull { id -> tracks.firstOrNull { it.id == id } }
    Column(Modifier.fillMaxSize()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 6.dp, end = 10.dp, top = 8.dp, bottom = 4.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onBack) {
                Icon(Icons.Rounded.ArrowBack, contentDescription = "Back")
            }
            Column(Modifier.weight(1f)) {
                Text(playlist.name, style = MaterialTheme.typography.titleLarge, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(
                    "${items.size} track(s)",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            IconButton(onClick = onRename) {
                Icon(Icons.Rounded.Edit, contentDescription = "Rename", tint = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            IconButton(onClick = onDelete) {
                Icon(Icons.Rounded.Delete, contentDescription = "Delete", tint = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        Row(Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
            Button(onClick = onPlayAll, modifier = Modifier.weight(1f)) {
                Icon(Icons.Rounded.PlayArrow, contentDescription = null, modifier = Modifier.size(20.dp))
                Spacer(Modifier.width(6.dp))
                Text("Play playlist")
            }
        }
        if (items.isEmpty()) {
            EmptyState(
                icon = Icons.Rounded.PlaylistPlay,
                title = "This playlist is empty",
                body = "Open your library and use the menu on any track to add it here."
            )
        } else {
            LazyColumn(Modifier.fillMaxSize()) {
                itemsIndexedCompat(items) { index, track ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onTrack(items, index) }
                            .padding(horizontal = 16.dp, vertical = 9.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Artwork(track.artwork, 50.dp, 13.dp)
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text(track.title, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(
                                track.artist.ifBlank { "Unknown artist" },
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        IconButton(onClick = { onRemove(track) }) {
                            Icon(
                                Icons.Rounded.Delete,
                                contentDescription = "Remove",
                                tint = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    }
                }
                item { Spacer(Modifier.height(16.dp)) }
            }
        }
    }
}

/* =========================== Player =========================== */

@Composable
private fun PlayerScreen(
    state: PlayerUiState,
    onClose: () -> Unit,
    onFavorite: () -> Unit,
    onAddToPlaylist: () -> Unit
) {
    val isFav = Store.favorites.collectAsState().value.contains(state.mediaId)
    var drag by remember { mutableStateOf<Float?>(null) }
    val duration = state.durationMs.coerceAtLeast(1L)

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(
                Brush.verticalGradient(
                    listOf(
                        MaterialTheme.colorScheme.surfaceVariant,
                        MaterialTheme.colorScheme.background
                    )
                )
            )
            .padding(horizontal = 24.dp)
            .verticalScroll(rememberScrollState())
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(top = 6.dp, bottom = 6.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onClose) {
                Icon(Icons.Rounded.ExpandMore, contentDescription = "Close player")
            }
            Text(
                "NOW PLAYING",
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.weight(1f),
                textAlign = androidx.compose.ui.text.style.TextAlign.Center
            )
            IconButton(onClick = onAddToPlaylist) {
                Icon(
                    Icons.Rounded.PlaylistAdd,
                    contentDescription = "Add to playlist",
                    tint = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }

        Spacer(Modifier.height(18.dp))

        val artModel = Play.artworkModel(state.artwork)
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .aspectRatio(1f)
                .clip(RoundedCornerShape(26.dp))
                .background(
                    Brush.linearGradient(
                        listOf(
                            MaterialTheme.colorScheme.surfaceVariant,
                            MaterialTheme.colorScheme.outlineVariant
                        )
                    )
                ),
            contentAlignment = Alignment.Center
        ) {
            if (artModel != null) {
                AsyncImage(
                    model = artModel,
                    contentDescription = null,
                    modifier = Modifier.fillMaxSize(),
                    contentScale = androidx.compose.ui.layout.ContentScale.Crop
                )
            } else {
                BrandMark(96.dp)
            }
        }

        Spacer(Modifier.height(26.dp))
        Text(
            state.title.ifBlank { "Nothing playing" },
            style = MaterialTheme.typography.headlineMedium,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis
        )
        Spacer(Modifier.height(4.dp))
        Text(
            state.artist.ifBlank { "Choose a track to start" },
            style = MaterialTheme.typography.bodyLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )

        Spacer(Modifier.height(18.dp))
        Slider(
            value = drag ?: (state.positionMs.toFloat() / duration),
            onValueChange = { drag = it },
            onValueChangeFinished = {
                drag?.let { Play.seekTo((it * duration).toLong()) }
                drag = null
            },
            colors = SliderDefaults.colors(
                thumbColor = BrandRed,
                activeTrackColor = BrandRed,
                inactiveTrackColor = MaterialTheme.colorScheme.outlineVariant
            )
        )
        Row(Modifier.fillMaxWidth()) {
            Text(
                formatDuration((drag ?: (state.positionMs.toFloat() / duration)) .let { (it * duration).toLong() }),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            Spacer(Modifier.weight(1f))
            Text(
                formatDuration(state.durationMs),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }

        Spacer(Modifier.height(10.dp))
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = { Play.toggleShuffle() }) {
                Icon(
                    Icons.Rounded.Shuffle,
                    contentDescription = "Shuffle",
                    tint = if (state.shuffle) BrandRed else MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            IconButton(onClick = { Play.prev() }) {
                Icon(Icons.Rounded.SkipPrevious, contentDescription = "Previous", modifier = Modifier.size(34.dp))
            }
            Surface(
                shape = CircleShape,
                color = BrandRed,
                modifier = Modifier
                    .size(68.dp)
                    .clickable { Play.toggle() }
            ) {
                Box(contentAlignment = Alignment.Center) {
                    Icon(
                        if (state.isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                        contentDescription = if (state.isPlaying) "Pause" else "Play",
                        tint = Color.White,
                        modifier = Modifier.size(36.dp)
                    )
                }
            }
            IconButton(onClick = { Play.next() }) {
                Icon(Icons.Rounded.SkipNext, contentDescription = "Next", modifier = Modifier.size(34.dp))
            }
            IconButton(onClick = { Play.cycleRepeat() }) {
                Icon(
                    when (state.repeatMode) {
                        androidx.media3.common.Player.REPEAT_MODE_ONE -> Icons.Rounded.RepeatOne
                        else -> Icons.Rounded.Repeat
                    },
                    contentDescription = "Repeat",
                    tint = if (state.repeatMode != androidx.media3.common.Player.REPEAT_MODE_OFF)
                        BrandRed else MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }

        Spacer(Modifier.height(14.dp))
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onFavorite) {
                Icon(
                    if (isFav) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                    contentDescription = "Favorite",
                    tint = if (isFav) BrandRed else MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            Text(
                if (state.count > 1) "Track ${state.index + 1} of ${state.count}" else "MOZIKA 8",
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 8.dp)
            )
            IconButton(onClick = onAddToPlaylist) {
                Icon(
                    Icons.Rounded.PlaylistAdd,
                    contentDescription = "Add to playlist",
                    tint = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
        Spacer(Modifier.height(10.dp))
    }
}

/* =========================== Settings =========================== */

@Composable
private fun SettingsScreen(
    userEmail: String?,
    userName: String,
    cloudConfigured: Boolean,
    cloudBusy: Boolean,
    cloudStatus: String,
    theme: String,
    trackCount: Int,
    playlistCount: Int,
    storage: Long,
    onTheme: (String) -> Unit,
    onSignIn: () -> Unit,
    onSignOut: () -> Unit,
    onSync: () -> Unit,
    onClearHistory: () -> Unit,
    onSite: () -> Unit
) {
    LazyColumn(Modifier.fillMaxSize()) {
        item { BrandHeader("Settings", "Appearance, account and storage") }

        item {
            SectionTitle("ACCOUNT")
            Card(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp),
                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceVariant)
            ) {
                Column(Modifier.padding(16.dp)) {
                    if (userEmail == null) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(
                                modifier = Modifier
                                    .size(44.dp)
                                    .clip(CircleShape)
                                    .background(MaterialTheme.colorScheme.outlineVariant),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(Icons.Rounded.Cloud, contentDescription = null, tint = BrandRed)
                            }
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Text("Local library", style = MaterialTheme.typography.titleSmall)
                                Text(
                                    "Your music stays on this device. Sign in to sync playlists and favorites.",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                        }
                        Spacer(Modifier.height(14.dp))
                        Button(onClick = onSignIn, modifier = Modifier.fillMaxWidth()) {
                            Icon(Icons.Rounded.Cloud, contentDescription = null, modifier = Modifier.size(18.dp))
                            Spacer(Modifier.width(8.dp))
                            Text("Continue with Google")
                        }
                        if (!cloudConfigured) {
                            Spacer(Modifier.height(8.dp))
                            Text(
                                "Cloud keys are not set in this build. The app works fully offline.",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    } else {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(
                                modifier = Modifier
                                    .size(44.dp)
                                    .clip(CircleShape)
                                    .background(BrandRed),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    (userName.ifBlank { userEmail }).take(1).uppercase(),
                                    color = Color.White,
                                    fontWeight = FontWeight.Bold
                                )
                            }
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Text(userName.ifBlank { "Google account" }, style = MaterialTheme.typography.titleSmall)
                                Text(
                                    userEmail,
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                        }
                        Spacer(Modifier.height(12.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            FilledTonalButton(onClick = onSync, enabled = !cloudBusy, modifier = Modifier.weight(1f)) {
                                if (cloudBusy) {
                                    CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                                } else {
                                    Icon(Icons.Rounded.Sync, contentDescription = null, modifier = Modifier.size(17.dp))
                                }
                                Spacer(Modifier.width(6.dp))
                                Text("Sync now")
                            }
                            OutlinedButton(onClick = onSignOut) {
                                Icon(Icons.Rounded.Logout, contentDescription = null, modifier = Modifier.size(17.dp))
                            }
                        }
                    }
                    if (cloudStatus.isNotBlank()) {
                        Spacer(Modifier.height(8.dp))
                        Text(
                            cloudStatus,
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }
            }
        }

        item {
            SectionTitle("APPEARANCE")
            Card(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp),
                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceVariant)
            ) {
                Column {
                    ChoiceRow("Dark", "Premium red on deep black", theme == "dark") { onTheme("dark") }
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    ChoiceRow("Light", "Clean white with red accents", theme == "light") { onTheme("light") }
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    ChoiceRow("System", "Follow your device setting", theme == "system") { onTheme("system") }
                }
            }
        }

        item {
            SectionTitle("STORAGE")
            Card(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp),
                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceVariant)
            ) {
                Column(Modifier.padding(16.dp)) {
                    SettingsRow(Icons.Rounded.LibraryMusic, "Tracks", trackCount.toString())
                    SettingsRow(Icons.Rounded.QueueMusic, "Playlists", playlistCount.toString())
                    SettingsRow(Icons.Rounded.FileDownload, "Saved audio", formatBytes(storage))
                    SettingsRow(Icons.Rounded.FolderOpen, "Downloads folder", "Music/MOZIKA 8")
                    Spacer(Modifier.height(6.dp))
                    Text(
                        "Audio files never leave your device. Only playlists, favorites and history are synced.",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
        }

        item {
            SectionTitle("ABOUT")
            Card(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp),
                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceVariant)
            ) {
                Column {
                    SettingsRow(Icons.Rounded.MusicNote, "Version", Config.VERSION)
                    SettingsRow(Icons.Rounded.Verified, "Edition", "Android · native")
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable(onClick = onSite)
                            .padding(horizontal = 16.dp, vertical = 13.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Rounded.OpenInNew, contentDescription = null, tint = BrandRed, modifier = Modifier.size(20.dp))
                        Spacer(Modifier.width(12.dp))
                        Text("More from Louay", style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
                    }
                }
            }
        }

        item {
            Text(
                "MOZIKA 8 plays and organizes audio you own. It saves direct audio links and official previews only, and never bypasses DRM or streaming protections.",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 20.dp, vertical = 18.dp)
            )
        }
        item { Spacer(Modifier.height(16.dp)) }
    }
}

@Composable
private fun SettingsRow(icon: ImageVector, label: String, value: String) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(icon, contentDescription = null, tint = BrandRed, modifier = Modifier.size(20.dp))
        Spacer(Modifier.width(12.dp))
        Text(label, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        Text(
            value,
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

/* helper: items with index, keeping LazyListScope clean */
private fun <T> androidx.compose.foundation.lazy.LazyListScope.itemsIndexedCompat(
    list: List<T>,
    row: @Composable (Int, T) -> Unit
) {
    items(list.size) { index -> row(index, list[index]) }
}
