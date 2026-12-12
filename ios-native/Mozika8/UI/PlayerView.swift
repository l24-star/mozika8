import SwiftUI

struct PlayerView: View {
    var theme: Theme
    @ObservedObject private var player = Player.shared
    @ObservedObject private var store = Store.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            Capsule()
                .fill(theme.border)
                .frame(width: 42, height: 5)
                .padding(.top, 12)

            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.muted)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                Spacer()
                Text("NOW PLAYING")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.muted)
                Spacer()
                Button {
                    if let id = player.current?.id, !id.hasPrefix("ext:") {
                        _ = store.toggleFavorite(id)
                    } else {
                        store.notify("Save this track first to add it to favorites.")
                    }
                } label: {
                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(isFavorite ? theme.red : theme.muted)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)

            ZStack {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(theme.surface2)
                    .shadow(color: Color.black.opacity(0.35), radius: 24, y: 12)
                ArtworkView(path: player.current?.artwork ?? "", size: 280, theme: theme)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            }
            .frame(width: 300, height: 300)
            .padding(.top, 6)

            VStack(spacing: 5) {
                Text(player.current?.title ?? "Nothing playing")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(theme.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Text(player.current?.artist.isEmpty == false ? player.current!.artist : "MOZIKA 8")
                    .font(.system(size: 14))
                    .foregroundStyle(theme.muted)
                    .lineLimit(1)
            }
            .padding(.horizontal, 24)

            VStack(spacing: 4) {
                Slider(
                    value: Binding(
                        get: { min(player.position, max(player.duration, 0.1)) },
                        set: { player.seek(to: $0) }
                    ),
                    in: 0...max(player.duration, 0.1)
                )
                .tint(theme.red)
                HStack {
                    Text(timeText(player.position))
                    Spacer()
                    Text(timeText(max(player.duration - player.position, 0)))
                }
                .font(.system(size: 11))
                .foregroundStyle(theme.muted)
            }
            .padding(.horizontal, 26)

            HStack(spacing: 26) {
                Button {
                    player.toggleShuffle()
                    store.notify(player.shuffle ? "Shuffle on" : "Shuffle off")
                } label: {
                    Image(systemName: "shuffle")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(player.shuffle ? theme.red : theme.muted)
                }
                .buttonStyle(.plain)

                Button {
                    player.previous()
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(theme.text)
                }
                .buttonStyle(.plain)

                Button {
                    player.toggle()
                } label: {
                    ZStack {
                        Circle()
                            .fill(theme.red)
                            .frame(width: 68, height: 68)
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(.white)
                            .offset(x: player.isPlaying ? 0 : 2)
                    }
                }
                .buttonStyle(.plain)

                Button {
                    player.next()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(theme.text)
                }
                .buttonStyle(.plain)

                Button {
                    player.cycleRepeat()
                    store.notify(player.repeatMode == 0 ? "Repeat off"
                                 : player.repeatMode == 1 ? "Repeat all" : "Repeat one")
                } label: {
                    Image(systemName: player.repeatMode == 2 ? "repeat.1" : "repeat")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(player.repeatMode > 0 ? theme.red : theme.muted)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 4)

            Spacer(minLength: 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.bg.ignoresSafeArea())
        .presentationDragIndicator(.hidden)
    }

    private var isFavorite: Bool {
        guard let id = player.current?.id else { return false }
        return store.isFavorite(id)
    }

    private func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
