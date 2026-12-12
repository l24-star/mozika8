import Foundation
import AVFoundation
import UIKit

@MainActor
final class Downloads: ObservableObject {
    static let shared = Downloads()

    @Published private(set) var jobs: [DownloadJob] = []

    private var session: URLSession!
    private var delegate: DownloaderDelegate!

    private init() {
        delegate = DownloaderDelegate(owner: self)
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) MOZIKA8/1.0"
        ]
        session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
    }

    // MARK: - queue

    func enqueue(_ hit: Hit) {
        guard hit.canSave, !hit.previewUrl.isEmpty else {
            var job = DownloadJob(title: hit.title, artist: hit.artist, artwork: hit.artwork)
            job.status = .failed
            job.message = hit.canPlay ? "No audio URL for this result." : "This result has no downloadable audio."
            jobs.insert(job, at: 0)
            Store.shared.notify(job.message)
            return
        }
        guard let url = URL(string: hit.previewUrl) else { return }

        let job = DownloadJob(title: hit.title, artist: hit.artist, artwork: hit.artwork,
                              url: hit.previewUrl, status: .queued, message: "Queued")
        jobs.insert(job, at: 0)

        let filename = Self.fileName(for: hit) + "." + Self.fileExtension(for: hit.previewUrl)
        let task = session.downloadTask(with: URLRequest(url: url))
        delegate.register(task.taskIdentifier,
                          destination: delegateDestination(jobId: job.id, filename: filename, hit: hit))
        update(job.id) { $0.status = .running; $0.message = "Connecting…"; $0.progress = 2 }
        task.resume()
    }

    struct Destination {
        var jobId: String
        var filename: String
        var hit: Hit
    }

    private func delegateDestination(jobId: String, filename: String, hit: Hit) -> Destination {
        Destination(jobId: jobId, filename: filename, hit: hit)
    }

    func clearFinished() {
        jobs.removeAll { $0.status == .done }
    }

    // MARK: - job updates (called on main)

    func update(_ id: String, _ block: (inout DownloadJob) -> Void) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        block(&jobs[index])
    }

    func progress(_ id: String, fraction: Double) {
        update(id) {
            $0.progress = min(max(fraction, 0.02), 0.97)
            $0.message = "\(Int(fraction * 100))%"
        }
    }

    func completed(_ id: String, fileURL: URL, hit: Hit) {
        update(id) {
            $0.progress = 1
            $0.status = .done
            $0.message = hit.isPreview ? "Saved 30-second preview" : "Saved to Files/MOZIKA 8"
        }
        Task {
            let track = await Self.track(from: fileURL, hit: hit)
            if Store.shared.add(track) {
                update(id) { $0.trackId = track.id }
            }
            Store.shared.notify(hit.isPreview ? "Saved the 30-second preview of \(track.title)" : "Saved \(track.title)")
        }
    }

    func failed(_ id: String, message: String) {
        update(id) { $0.status = .failed; $0.message = message }
    }

    // MARK: - import

    func importFiles(_ urls: [URL]) {
        Task {
            var added = 0
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }

                let destination = Store.shared.documentsDir
                    .appendingPathComponent(url.lastPathComponent)
                var final = destination
                var counter = 2
                while FileManager.default.fileExists(atPath: final.path) {
                    let base = url.deletingPathExtension().lastPathComponent
                    final = Store.shared.documentsDir
                        .appendingPathComponent("\(base) (\(counter)).\(url.pathExtension)")
                    counter += 1
                }
                do {
                    try FileManager.default.copyItem(at: url, to: final)
                } catch {
                    continue
                }
                let track = await Self.track(from: final, hit: nil)
                if Store.shared.add(track) { added += 1 }
            }
            Store.shared.notify(added == 0 ? "Those files are already imported." : "Imported \(added) track(s).")
        }
    }

    // MARK: - helpers

    static func track(from url: URL, hit: Hit?) async -> Track {
        let asset = AVURLAsset(url: url)
        var durationMs: Double = 0
        if let duration = try? await asset.load(.duration) {
            durationMs = duration.seconds.isFinite ? duration.seconds * 1000 : 0
        }
        var title = url.deletingPathExtension().lastPathComponent
        var artist = hit?.artist ?? ""
        var album = hit?.album ?? ""
        var artwork = hit?.artwork ?? ""

        let metadata = (try? await asset.load(.commonMetadata)) ?? []
        for item in metadata {
            guard let key = item.commonKey else { continue }
            switch key {
            case .commonKeyTitle:
                if let value = try? await item.load(.stringValue), let text = value, !text.isEmpty { title = text }
            case .commonKeyArtist:
                if let value = try? await item.load(.stringValue), let text = value, !text.isEmpty { artist = text }
            case .commonKeyAlbumName:
                if let value = try? await item.load(.stringValue), let text = value, !text.isEmpty { album = text }
            case .commonKeyArtwork:
                if let value = try? await item.load(.dataValue), let data = value {
                    let file = Store.shared.dataDir.appendingPathComponent("art-\(UUID().uuidString).jpg")
                    try? data.write(to: file)
                    artwork = file.path
                }
            default:
                break
            }
        }

        return Track(title: title, artist: artist, album: album, artwork: artwork,
                     path: url.path, durationMs: durationMs,
                     source: hit == nil ? "local" : (hit!.isPreview ? "preview" : "download"))
    }

    static func sanitize(_ text: String) -> String {
        let invalid = CharacterSet(charactersIn: "\\/:*?\"<>|")
        var clean = text.components(separatedBy: invalid).joined(separator: " ")
        clean = clean.split(separator: " ").joined(separator: " ")
        if clean.count > 90 { clean = String(clean.prefix(90)) }
        return clean.isEmpty ? "MOZIKA 8 track" : clean
    }

    static func fileName(for hit: Hit) -> String {
        let title = sanitize(hit.title.isEmpty ? "MOZIKA 8 track" : hit.title)
        let artist = sanitize(hit.artist.isEmpty ? "MOZIKA 8" : hit.artist)
        return "\(title) - \(artist)" + (hit.isPreview ? " (30s preview)" : "")
    }

    static func fileExtension(for url: String) -> String {
        let path = url.split(separator: "?").first.map(String.init) ?? url
        let ext = (path as NSString).pathExtension.lowercased()
        let known = ["mp3", "m4a", "aac", "wav", "ogg", "oga", "flac", "opus", "webm"]
        return known.contains(ext) ? ext : "m4a"
    }
}

/// URLSession delegate — all state here is touched from the session's serial delegate queue.
final class DownloaderDelegate: NSObject, URLSessionDownloadDelegate {
    private weak var owner: Downloads?
    private let lock = NSLock()
    private var destinations: [Int: Downloads.Destination] = [:]

    init(owner: Downloads) {
        self.owner = owner
    }

    func register(_ taskIdentifier: Int, destination: Downloads.Destination) {
        lock.lock(); defer { lock.unlock() }
        destinations[taskIdentifier] = destination
    }

    private func destination(for identifier: Int) -> Downloads.Destination? {
        lock.lock(); defer { lock.unlock() }
        return destinations[identifier]
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0,
              let destination = destination(for: downloadTask.taskIdentifier) else { return }
        let fraction = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        Task { @MainActor in
            self.owner?.progress(destination.jobId, fraction: fraction)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard let destination = destination(for: downloadTask.taskIdentifier) else { return }
        let finalURL = Store.shared.documentsDir.appendingPathComponent(destination.filename)
        do {
            if FileManager.default.fileExists(atPath: finalURL.path) {
                try FileManager.default.removeItem(at: finalURL)
            }
            try FileManager.default.moveItem(at: location, to: finalURL)
            Task { @MainActor in
                self.owner?.completed(destination.jobId, fileURL: finalURL, hit: destination.hit)
            }
        } catch {
            Task { @MainActor in
                self.owner?.failed(destination.jobId, message: error.localizedDescription)
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, let destination = destination(for: task.taskIdentifier) else { return }
        Task { @MainActor in
            self.owner?.failed(destination.jobId, message: error.localizedDescription)
        }
    }
}
