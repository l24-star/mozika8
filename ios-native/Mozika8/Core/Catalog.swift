import Foundation

enum CatalogError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}

struct ResolveResult {
    var hit: Hit?
    var error: String = ""
}

actor Catalog {
    static let shared = Catalog()

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) MOZIKA8/1.0",
            "Accept": "application/json"
        ]
        return URLSession(configuration: config)
    }()

    // MARK: - search

    func search(_ raw: String) async -> [Hit] {
        let term = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return [] }

        if let hits = try? await searchDeezer(term), !hits.isEmpty {
            return hits
        }
        if let hits = try? await searchItunes(term), !hits.isEmpty {
            return hits
        }
        return []
    }

    private func searchDeezer(_ term: String) async throws -> [Hit] {
        guard let encoded = term.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://api.deezer.com/search?q=\(encoded)&limit=30") else {
            return []
        }
        let (data, _) = try await session.data(from: url)
        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let rows = root?["data"] as? [[String: Any]] else { return [] }
        return rows.map { row in
            let album = row["album"] as? [String: Any] ?? [:]
            let artist = row["artist"] as? [String: Any] ?? [:]
            let art = (album["cover_xl"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? (album["cover_big"] as? String)
                ?? ""
            let preview = row["preview"] as? String ?? ""
            return Hit(id: String(describing: row["id"] ?? ""),
                       title: row["title"] as? String ?? "",
                       artist: artist["name"] as? String ?? "",
                       album: album["title"] as? String ?? "",
                       artwork: art,
                       previewUrl: preview,
                       source: "deezer",
                       durationMs: preview.isEmpty ? 0 : 30_000,
                       fullDurationMs: Double(row["duration"] as? Int ?? 0) * 1000)
        }
    }

    private func searchItunes(_ term: String) async throws -> [Hit] {
        guard let encoded = term.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://itunes.apple.com/search?term=\(encoded)&media=music&entity=song&limit=30") else {
            return []
        }
        let (data, _) = try await session.data(from: url)
        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let rows = root?["results"] as? [[String: Any]] else { return [] }
        return rows.map { row in
            let art = (row["artworkUrl100"] as? String ?? "").replacingOccurrences(of: "100x100", with: "600x600")
            let preview = row["previewUrl"] as? String ?? ""
            return Hit(id: String(describing: row["trackId"] ?? ""),
                       title: row["trackName"] as? String ?? "",
                       artist: row["artistName"] as? String ?? "",
                       album: row["collectionName"] as? String ?? "",
                       artwork: art,
                       previewUrl: preview,
                       source: "apple",
                       durationMs: preview.isEmpty ? 0 : 30_000,
                       fullDurationMs: Double(row["trackTimeMillis"] as? Int ?? 0))
        }
    }

    // MARK: - lookup

    func lookupDeezer(_ id: String) async -> Hit? {
        guard let url = URL(string: "https://api.deezer.com/track/\(id)"),
              let (data, _) = try? await session.data(from: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["error"] == nil else { return nil }
        let album = root["album"] as? [String: Any] ?? [:]
        let artist = root["artist"] as? [String: Any] ?? [:]
        let preview = root["preview"] as? String ?? ""
        return Hit(id: String(describing: root["id"] ?? ""),
                   title: root["title"] as? String ?? "",
                   artist: artist["name"] as? String ?? "",
                   album: album["title"] as? String ?? "",
                   artwork: album["cover_xl"] as? String ?? "",
                   previewUrl: preview,
                   source: "deezer",
                   durationMs: preview.isEmpty ? 0 : 30_000,
                   fullDurationMs: Double(root["duration"] as? Int ?? 0) * 1000)
    }

    func lookupItunes(_ id: String) async -> Hit? {
        guard let url = URL(string: "https://itunes.apple.com/lookup?id=\(id)&entity=song"),
              let (data, _) = try? await session.data(from: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = root["results"] as? [[String: Any]],
              let row = rows.first else { return nil }
        let art = (row["artworkUrl100"] as? String ?? "").replacingOccurrences(of: "100x100", with: "600x600")
        let preview = row["previewUrl"] as? String ?? ""
        return Hit(id: String(describing: row["trackId"] ?? ""),
                   title: row["trackName"] as? String ?? "",
                   artist: row["artistName"] as? String ?? "",
                   album: row["collectionName"] as? String ?? "",
                   artwork: art,
                   previewUrl: preview,
                   source: "apple",
                   durationMs: preview.isEmpty ? 0 : 30_000,
                   fullDurationMs: Double(row["trackTimeMillis"] as? Int ?? 0))
    }

    // MARK: - link resolution

    func resolve(_ raw: String) async -> ResolveResult {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return ResolveResult(hit: nil, error: "Paste a link first.") }
        let lower = text.lowercased()

        if lower.contains("spotify.com") || lower.contains("spotify.link") {
            if let page = await oembed(text, source: "spotify",
                                       endpoint: "https://open.spotify.com/oembed?url=") {
                return ResolveResult(hit: page)
            }
            return ResolveResult(hit: nil, error: "That Spotify link could not be read. Check it, or paste a direct audio URL.")
        }
        if lower.contains("music.youtube") || lower.contains("youtube.com") || lower.contains("youtu.be") {
            if let page = await oembed(text, source: "youtube",
                                       endpoint: "https://www.youtube.com/oembed?format=json&url=") {
                return ResolveResult(hit: page)
            }
            return ResolveResult(hit: nil, error: "That YouTube link could not be read. Check it, or paste a direct audio URL.")
        }
        if lower.contains("soundcloud.com") {
            if let page = await oembed(text, source: "soundcloud",
                                       endpoint: "https://soundcloud.com/oembed?format=json&url=") {
                return ResolveResult(hit: page)
            }
            return ResolveResult(hit: nil, error: "That SoundCloud link could not be read. Check it, or paste a direct audio URL.")
        }

        if let id = firstMatch(in: lower, pattern: #"deezer\.com/(?:[a-z]{2}/)?track/(\d+)"#) {
            if let hit = await lookupDeezer(id) { return ResolveResult(hit: hit) }
            return ResolveResult(hit: nil, error: "That Deezer track could not be loaded.")
        }

        if lower.contains("music.apple.com") || lower.contains("itunes.apple.com") {
            let id = firstMatch(in: text, pattern: #"[?&]i=(\d+)"#)
                ?? firstMatch(in: text, pattern: #"/(\d{6,})"#)
            if let id, let hit = await lookupItunes(id) {
                return ResolveResult(hit: hit)
            }
            return ResolveResult(hit: nil, error: "That Apple Music track could not be loaded.")
        }

        let audioExtensions = ["mp3", "m4a", "aac", "wav", "ogg", "oga", "flac", "opus", "webm"]
        let pathLower = lower.split(separator: "?").first.map(String.init) ?? lower
        let looksAudio = audioExtensions.contains { pathLower.hasSuffix("." + $0) }

        if looksAudio || lower.hasPrefix("http") {
            let probe = await probe(text)
            if looksAudio || probe.hasPrefix("audio") {
                var name = (text.split(separator: "/").last.map(String.init) ?? "")
                    .split(separator: "?").first.map(String.init) ?? ""
                if let dot = name.lastIndex(of: ".") { name = String(name[..<dot]) }
                name = name.replacingOccurrences(of: "_", with: " ")
                    .replacingOccurrences(of: "-", with: " ")
                    .trimmingCharacters(in: .whitespaces)
                if name.isEmpty { name = "Direct audio" }
                return ResolveResult(hit: Hit(id: "link",
                                              title: name.capitalized,
                                              artist: "Direct link",
                                              previewUrl: text,
                                              source: "link",
                                              direct: true,
                                              notice: "Direct audio file. It is downloaded and saved exactly as the server provides it."))
            }
            return ResolveResult(hit: nil, error: "That link is not a direct audio file.")
        }

        return ResolveResult(hit: nil,
                             error: "Unsupported link. Use a direct audio URL or a Deezer / Apple Music track link.")
    }

    private func oembed(_ pageUrl: String, source: String, endpoint: String) async -> Hit? {
        guard let encoded = pageUrl.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: endpoint + encoded),
              let (data, _) = try? await session.data(from: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let title = root["title"] as? String ?? ""
        let author = root["author_name"] as? String ?? ""
        let thumb = root["thumbnail_url"] as? String ?? ""
        if title.isEmpty && thumb.isEmpty { return nil }
        let notice: String
        switch source {
        case "youtube":
            notice = "YouTube does not offer an authorized full-track audio file. Open the official video, or paste a direct audio link to save full-length audio."
        case "spotify":
            notice = "Spotify streams are protected and cannot be downloaded by MOZIKA 8. Open the track in Spotify, or paste a direct audio link."
        default:
            notice = "Most SoundCloud tracks can only be played on SoundCloud. Open the official page, or paste a direct audio link."
        }
        return Hit(id: "\(source):\(pageUrl)",
                   title: title,
                   artist: author,
                   artwork: thumb,
                   source: source,
                   notice: notice)
    }

    private func probe(_ urlString: String) async -> String {
        guard let url = URL(string: urlString) else { return "" }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        if let (_, response) = try? await session.data(for: request),
           let http = response as? HTTPURLResponse,
           let type = http.value(forHTTPHeaderField: "Content-Type") {
            return type.lowercased()
        }
        return ""
    }

    private func firstMatch(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              match.numberOfRanges > 1,
              let captured = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[captured])
    }
}
