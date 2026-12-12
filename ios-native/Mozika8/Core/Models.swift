import Foundation

struct Track: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var title: String
    var artist: String = ""
    var album: String = ""
    var artwork: String = ""
    var path: String = ""
    var durationMs: Double = 0
    var source: String = "local"
    var addedAt: Double = Date().timeIntervalSince1970 * 1000

    var subtitle: String {
        [artist.isEmpty ? "Unknown artist" : artist, timeText, source == "preview" ? "preview" : ""]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    var timeText: String {
        guard durationMs > 0 else { return "" }
        let total = Int(durationMs / 1000)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct Playlist: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var name: String = "New playlist"
    var trackIds: [String] = []
    var createdAt: Double = Date().timeIntervalSince1970 * 1000
    var countText: String { "\(trackIds.count) track(s)" }
}

struct Hit: Identifiable, Hashable {
    var id: String = ""
    var title: String = ""
    var artist: String = ""
    var album: String = ""
    var artwork: String = ""
    var previewUrl: String = ""
    var source: String = "deezer"
    /// Length of the audio MOZIKA 8 can really play. Previews are 30 s.
    var durationMs: Double = 0
    /// Length the catalog advertises for the full song. Never used as play time.
    var fullDurationMs: Double = 0
    var direct: Bool = false
    var notice: String = ""

    var isPreview: Bool {
        (source == "deezer" || source == "apple") && !previewUrl.isEmpty
    }

    var canPlay: Bool { !previewUrl.isEmpty }
    var canSave: Bool { canPlay || direct }

    var timeText: String {
        guard durationMs > 0 else { return "" }
        let total = Int(durationMs / 1000)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    var fullText: String {
        guard fullDurationMs > 0 else { return "" }
        let total = Int(fullDurationMs / 1000)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    var subtitle: String {
        var parts: [String] = []
        if !artist.isEmpty { parts.append(artist) }
        if !album.isEmpty { parts.append(album) }
        if !timeText.isEmpty { parts.append(timeText) }
        if isPreview { parts.append("official 30-second preview") }
        else if direct { parts.append("audio file") }
        return parts.joined(separator: " · ")
    }
}

struct DownloadJob: Identifiable, Hashable {
    enum Status: String { case queued, running, done, failed }
    var id: String = UUID().uuidString
    var title: String = ""
    var artist: String = ""
    var artwork: String = ""
    var url: String = ""
    var trackId: String = ""
    var progress: Double = 0
    var status: Status = .queued
    var message: String = "Queued"

    var isActive: Bool { status == .queued || status == .running }
}

struct Prefs: Codable {
    var theme: String = "dark"
    var lastSync: Double = 0
}

struct LibraryState: Codable {
    var tracks: [Track] = []
    var favorites: [String] = []
    var history: [String] = []
    var playlists: [Playlist] = []
    var prefs: Prefs = Prefs()
}
