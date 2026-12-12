import SwiftUI

struct PlaylistsView: View {
    var theme: Theme
    @ObservedObject private var store = Store.shared
    @State private var showNew = false
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            Group {
                if store.playlists.isEmpty {
                    VStack {
                        EmptyState(icon: "rectangle.stack",
                                   title: "Build your first playlist",
                                   message: "Group favorites and moods into collections.",
                                   theme: theme)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                    .background(theme.bg)
                } else {
                    List {
                        ForEach(store.playlists) { playlist in
                            NavigationLink(value: playlist) {
                                HStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(theme.red)
                                        Image(systemName: "music.note")
                                            .foregroundStyle(.white)
                                    }
                                    .frame(width: 46, height: 46)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(playlist.name)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(theme.text)
                                            .lineLimit(1)
                                        Text(playlist.countText)
                                            .font(.system(size: 12))
                                            .foregroundStyle(theme.muted)
                                    }
                                }
                                .padding(.vertical, 3)
                            }
                            .listRowBackground(theme.bg)
                            .listRowSeparatorTint(theme.border)
                        }
                        .onDelete { indexSet in
                            for index in indexSet { store.deletePlaylist(store.playlists[index].id) }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(theme.bg)
                }
            }
            .navigationTitle("Playlists")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        newName = ""
                        showNew = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .tint(theme.red)
                }
            }
            .navigationDestination(for: Playlist.self) { playlist in
                PlaylistDetailView(playlistId: playlist.id, theme: theme)
            }
            .alert("New playlist", isPresented: $showNew) {
                TextField("Playlist name", text: $newName)
                Button("Create") {
                    let playlist = store.createPlaylist(newName)
                    store.notify("Created \(playlist.name).")
                }
                Button("Cancel", role: .cancel) { }
            }
        }
    }
}

struct PlaylistDetailView: View {
    var playlistId: String
    var theme: Theme

    @ObservedObject private var store = Store.shared
    @ObservedObject private var player = Player.shared

    @Environment(\.dismiss) private var dismiss
    @State private var showRename = false
    @State private var draftName = ""
    @State private var showDelete = false

    private var playlist: Playlist? {
        store.playlists.first { $0.id == playlistId }
    }

    private var tracks: [Track] {
        guard let playlist else { return [] }
        return store.tracks(in: playlist)
    }

    var body: some View {
        Group {
            if let playlist {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(playlist.name)
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(theme.text)
                        Text(playlist.countText)
                            .font(.system(size: 12))
                            .foregroundStyle(theme.muted)
                    }
                    .padding(.horizontal, 20)

                    HStack(spacing: 8) {
                        Button {
                            guard !tracks.isEmpty else {
                                store.notify("This playlist is empty.")
                                return
                            }
                            player.play(tracks, at: 0)
                        } label: {
                            Label("Play playlist", systemImage: "play.fill")
                        }
                        .buttonStyle(PrimaryButtonStyle(theme: theme))

                        Button("Rename") {
                            draftName = playlist.name
                            showRename = true
                        }
                        .buttonStyle(GhostButtonStyle(theme: theme))

                        Button("Delete") { showDelete = true }
                            .buttonStyle(GhostButtonStyle(theme: theme))
                    }
                    .padding(.horizontal, 20)

                    if tracks.isEmpty {
                        EmptyState(icon: "music.note.list",
                                   title: "This playlist is empty",
                                   message: "Use the ⋯ menu on a track to add it here.",
                                   theme: theme)
                        Spacer()
                    } else {
                        List {
                            ForEach(tracks) { track in
                                TrackRow(track: track,
                                         theme: theme,
                                         isCurrent: player.current?.id == track.id,
                                         isFavorite: store.isFavorite(track.id)) {
                                    _ = store.toggleFavorite(track.id)
                                }
                                .listRowBackground(theme.bg)
                                .listRowSeparatorTint(theme.border)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if let index = tracks.firstIndex(of: track) {
                                        player.play(tracks, at: index)
                                    }
                                }
                                .swipeActions {
                                    Button(role: .destructive) {
                                        store.remove(track.id, fromPlaylist: playlist.id)
                                    } label: {
                                        Label("Remove", systemImage: "minus.circle")
                                    }
                                }
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .background(theme.bg)
                    }
                }
                .background(theme.bg)
                .navigationTitle(playlist.name)
                .navigationBarTitleDisplayMode(.inline)
            } else {
                Text("Playlist not found")
                    .foregroundStyle(theme.muted)
            }
        }
        .alert("Rename playlist", isPresented: $showRename) {
            TextField("Name", text: $draftName)
            Button("Save") { store.renamePlaylist(playlistId, to: draftName) }
            Button("Cancel", role: .cancel) { }
        }
        .alert("Delete playlist?", isPresented: $showDelete) {
            Button("Delete", role: .destructive) {
                store.deletePlaylist(playlistId)
                dismiss()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("The tracks stay in your library.")
        }
    }
}
