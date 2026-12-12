import Foundation
import AVFoundation
import MediaPlayer

@MainActor
final class Player: ObservableObject {
    static let shared = Player()

    private let av = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?

    @Published private(set) var current: Track?
    @Published private(set) var queue: [Track] = []
    @Published private(set) var index: Int = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var position: Double = 0
    @Published private(set) var duration: Double = 0
    @Published var shuffle = false
    /// 0 = off, 1 = repeat all, 2 = repeat one
    @Published var repeatMode = 0

    private init() {
        configureSession()
        timeObserver = av.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                self.position = time.seconds
                if let d = self.av.currentItem?.duration.seconds, d.isFinite, d > 0 {
                    self.duration = d
                    self.updateNowPlaying()
                }
            }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] note in
            Task { @MainActor in
                guard let self else { return }
                guard let item = note.object as? AVPlayerItem, item === self.av.currentItem else { return }
                self.handleEnded()
            }
        }
        setupRemoteCommands()
    }

    private func configureSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            print("MOZIKA 8 audio session:", error)
        }
    }

    var hasTrack: Bool { current != nil }

    // MARK: - queue

    func play(_ list: [Track], at start: Int = 0) {
        queue = list
        guard !list.isEmpty else { return }
        index = min(max(start, 0), list.count - 1)
        openCurrent()
    }

    func playExternal(_ hit: Hit) {
        guard !hit.previewUrl.isEmpty else {
            Store.shared.notify("No playable audio for this result.")
            return
        }
        let track = Track(id: "ext:" + (hit.id.isEmpty ? UUID().uuidString : hit.id),
                          title: hit.title,
                          artist: hit.artist,
                          album: hit.album,
                          artwork: hit.artwork,
                          path: hit.previewUrl,
                          durationMs: hit.durationMs > 0 ? hit.durationMs : 30000,
                          source: "preview")
        play([track], at: 0)
    }

    private func openCurrent() {
        guard index >= 0, index < queue.count else { return }
        let track = queue[index]
        current = track
        let url: URL?
        if track.path.lowercased().hasPrefix("http") {
            url = URL(string: track.path)
        } else {
            url = URL(fileURLWithPath: track.path)
        }
        guard let url else {
            Store.shared.notify("This track cannot be played.")
            return
        }
        let item = AVPlayerItem(url: url)
        av.replaceCurrentItem(with: item)
        av.play()
        isPlaying = true
        position = 0
        duration = track.durationMs > 0 ? track.durationMs / 1000 : 0
        if !track.id.hasPrefix("ext:") {
            Store.shared.touch(track.id)
        }
        updateNowPlaying()
    }

    // MARK: - transport

    func toggle() {
        guard av.currentItem != nil else {
            if !queue.isEmpty { openCurrent() }
            return
        }
        if isPlaying {
            av.pause()
            isPlaying = false
        } else {
            av.play()
            isPlaying = true
        }
        updateNowPlaying()
    }

    func next(auto: Bool = false) {
        guard !queue.isEmpty else { return }
        if index >= queue.count - 1 {
            if auto && repeatMode == 0 {
                av.pause()
                isPlaying = false
                return
            }
            index = 0
        } else {
            index += 1
        }
        openCurrent()
    }

    func previous() {
        guard !queue.isEmpty else { return }
        if position > 3 {
            seek(to: 0)
            return
        }
        index = index <= 0 ? queue.count - 1 : index - 1
        openCurrent()
    }

    func seek(to seconds: Double) {
        let time = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        av.seek(to: time)
        position = max(0, seconds)
    }

    func stop() {
        av.pause()
        isPlaying = false
    }

    func toggleShuffle() { shuffle.toggle() }

    func cycleRepeat() { repeatMode = (repeatMode + 1) % 3 }

    private func handleEnded() {
        if repeatMode == 2 {
            av.seek(to: .zero)
            av.play()
            isPlaying = true
            return
        }
        next(auto: true)
    }

    // MARK: - lock screen

    private func updateNowPlaying() {
        guard let track = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist.isEmpty ? "MOZIKA 8" : track.artist,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let url = URL(string: track.artwork),
           let data = try? Data(contentsOf: url),
           let image = UIImage(data: data) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let self else { return .commandFailed }
                if !self.isPlaying { self.toggle() }
            }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let self else { return .commandFailed }
                if self.isPlaying { self.toggle() }
            }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let target = event.positionTime
            Task { @MainActor in self?.seek(to: target) }
            return .success
        }
    }
}
