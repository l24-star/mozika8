import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    var theme: Theme
    @ObservedObject private var store = Store.shared
    @ObservedObject private var player = Player.shared

    private enum Filter: String, CaseIterable {
        case all = "All"
        case favorites = "Favorites"
        case recent = "Recently played"
    }

    @State private var filter: Filter = .all
    @State private var showImporter = false
    @State private var showActions = false
    @State private var actionTrack: Track?

    private var tracks: [Track] {
        switch filter {
        case .all: return store.tracks
        case .favorites: return store.tracks.filter { store.favorites.contains($0.id) }
        case .recent: return store.recentTracks()
        }
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 10) {
                        BrandLogo(size: 38)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("MOZIKA 8")
                                .font(.system(size: 11, weight: .bold))
                                .tracking(1.6)
                                .foregroundStyle(theme.red)
                            Text("Library")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(theme.text)
                        }
                    }
                    Text("Your music, played natively on iPhone and iPad.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(theme.muted)
                }
                .padding(.horizontal, 20)

                HStack(spacing: 10) {
                    stat("\(store.tracks.count)", "tracks")
                    stat("\(store.playlists.count)", "playlists")
                    stat("\(store.favorites.count)", "favorites")
                }
                .padding(.horizontal, 20)

                HStack(spacing: 8) {
                    Button {
                        showImporter = true
                    } label: {
                        Label("Import audio", systemImage: "plus")
                    }
                    .buttonStyle(PrimaryButtonStyle(theme: theme))

                    Button {
                        guard !tracks.isEmpty else {
                            store.notify("Nothing to play yet.")
                            return
                        }
                        player.play(tracks, at: 0)
                    } label: {
                        Label("Play all", systemImage: "play.fill")
                    }
                    .buttonStyle(GhostButtonStyle(theme: theme))

                    Button {
                        guard !tracks.isEmpty else { return }
                        player.toggleShuffle()
                        var shuffled = tracks
                        shuffled.shuffle()
                        player.play(shuffled, at: 0)
                    } label: {
                        Image(systemName: "shuffle")
                    }
                    .buttonStyle(GhostButtonStyle(theme: theme))
                }
                .padding(.horizontal, 20)

                HStack(spacing: 8) {
                    ForEach(Filter.allCases, id: \.self) { item in
                        Button {
                            filter = item
                        } label: {
                            Text(item.rawValue)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(filter == item ? .white : theme.text)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 7)
                                .background(filter == item ? theme.red : theme.surface2)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }
                .padding(.horizontal, 20)

                if tracks.isEmpty {
                    EmptyState(icon: "music.note.list",
                               title: "Your library is ready",
                               message: "Import audio files from Files, or save official previews and direct links from Search.",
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
                                    store.remove(track.id)
                                    store.notify("Removed from library.")
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                                Button {
                                    actionTrack = track
                                } label: {
                                    Label("Playlist", systemImage: "text.badge.plus")
                                }
                                .tint(theme.red)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(theme.bg)
                }
            }
            .padding(.top, 12)
            .background(theme.bg)
            .fileImporter(isPresented: $showImporter,
                          allowedContentTypes: [.audio, .mp3, .mpeg4Audio, .wav, .aiff, .midi],
                          allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    Downloads.shared.importFiles(urls)
                    store.notify("Importing \(urls.count) file(s)…")
                case .failure(let error):
                    store.notify(error.localizedDescription)
                }
            }
            .confirmationDialog("Add to playlist",
                                isPresented: Binding(
                                    get: { actionTrack != nil },
                                    set: { if !$0 { actionTrack = nil } }
                                ),
                                titleVisibility: .visible) {
                ForEach(store.playlists) { playlist in
                    Button(playlist.name) {
                        if let track = actionTrack {
                            if store.add(track.id, toPlaylist: playlist.id) {
                                store.notify("Added to \(playlist.name).")
                            } else {
                                store.notify("Already in \(playlist.name).")
                            }
                        }
                        actionTrack = nil
                    }
                }
                Button("New playlist") {
                    if let track = actionTrack {
                        let playlist = store.createPlaylist("New playlist")
                        _ = store.add(track.id, toPlaylist: playlist.id)
                        store.notify("Created \(playlist.name).")
                    }
                    actionTrack = nil
                }
                Button("Cancel", role: .cancel) { actionTrack = nil }
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(theme.text)
            Text(label.uppercased())
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(theme.surface2)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(theme.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
