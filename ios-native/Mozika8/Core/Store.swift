import Foundation
import SwiftUI

@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published private(set) var tracks: [Track] = []
    @Published private(set) var favorites: Set<String> = []
    @Published private(set) var history: [String] = []
    @Published private(set) var playlists: [Playlist] = []
    @Published var theme: String = "dark"
    @Published var lastSync: Double = 0
    @Published var toast: String?

    private var toastTask: Task<Void, Never>?
    private let io = DispatchQueue(label: "mozika8.store", qos: .utility)

    var dataDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("MOZIKA 8", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    var documentsDir: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MOZIKA 8", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var libraryFile: URL { dataDir.appendingPathComponent("library.json") }

    init() {
        load()
    }

    // MARK: - persistence

    func load() {
        guard let data = try? Data(contentsOf: libraryFile) else { return }
        let decoder = JSONDecoder()
        guard let state = try? decoder.decode(LibraryState.self, from: data) else { return }
        tracks = state.tracks.filter { !$0.path.isEmpty }
        favorites = Set(state.favorites)
        history = state.history.filter { id in tracks.contains { $0.id == id } }
        playlists = state.playlists
        theme = state.prefs.theme
        lastSync = state.prefs.lastSync
    }

    func save() {
        let state = LibraryState(tracks: tracks,
                                 favorites: Array(favorites),
                                 history: history,
                                 playlists: playlists,
                                 prefs: Prefs(theme: theme, lastSync: lastSync))
        let url = libraryFile
        io.async {
            do {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted]
                let data = try encoder.encode(state)
                try data.write(to: url, options: .atomic)
            } catch {
                print("MOZIKA 8 save failed:", error)
            }
        }
    }

    // MARK: - library

    func add(_ track: Track) -> Bool {
        if tracks.contains(where: { $0.path.caseInsensitiveCompare(track.path) == .orderedSame }) {
            return false
        }
        tracks.insert(track, at: 0)
        save()
        return true
    }

    func remove(_ id: String) {
        tracks.removeAll { $0.id == id }
        favorites.remove(id)
        history.removeAll { $0 == id }
        for i in playlists.indices {
            playlists[i].trackIds.removeAll { $0 == id }
        }
        save()
    }

    func track(_ id: String) -> Track? {
        tracks.first { $0.id == id }
    }

    func toggleFavorite(_ id: String) -> Bool {
        if favorites.contains(id) {
            favorites.remove(id)
            save()
            return false
        }
        favorites.insert(id)
        save()
        return true
    }

    func isFavorite(_ id: String) -> Bool { favorites.contains(id) }

    func addFavorites(_ ids: Set<String>) {
        guard !ids.isEmpty else { return }
        favorites.formUnion(ids)
        save()
    }

    func importPlaylist(_ playlist: Playlist) {
        guard !playlists.contains(where: { $0.id == playlist.id }) else { return }
        playlists.append(playlist)
        save()
    }

    func touch(_ id: String) {
        guard track(id) != nil else { return }
        history.removeAll { $0 == id }
        history.insert(id, at: 0)
        if history.count > 120 { history = Array(history.prefix(120)) }
        save()
    }

    func recentTracks(limit: Int = 30) -> [Track] {
        history.compactMap { track($0) }.prefix(limit).map { $0 }
    }

    // MARK: - playlists

    @discardableResult
    func createPlaylist(_ name: String) -> Playlist {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let playlist = Playlist(name: trimmed.isEmpty ? "New playlist" : trimmed)
        playlists.insert(playlist, at: 0)
        save()
        return playlist
    }

    func renamePlaylist(_ id: String, to name: String) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        playlists[index].name = trimmed
        save()
    }

    func deletePlaylist(_ id: String) {
        playlists.removeAll { $0.id == id }
        save()
    }

    @discardableResult
    func add(_ trackId: String, toPlaylist playlistId: String) -> Bool {
        guard let index = playlists.firstIndex(where: { $0.id == playlistId }) else { return false }
        if playlists[index].trackIds.contains(trackId) { return false }
        playlists[index].trackIds.append(trackId)
        save()
        return true
    }

    func remove(_ trackId: String, fromPlaylist playlistId: String) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        playlists[index].trackIds.removeAll { $0 == trackId }
        save()
    }

    func tracks(in playlist: Playlist) -> [Track] {
        playlist.trackIds.compactMap { track($0) }
    }

    func setTheme(_ value: String) {
        theme = value
        save()
    }

    // MARK: - feedback

    func notify(_ message: String) {
        toast = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    func storageBytes() -> Int64 {
        var total: Int64 = 0
        for track in tracks {
            if let size = try? FileManager.default.attributesOfItem(atPath: track.path)[.size] as? NSNumber {
                total += size.int64Value
            }
        }
        return total
    }
}
