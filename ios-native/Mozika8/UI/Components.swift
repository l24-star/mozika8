import SwiftUI

struct ArtworkView: View {
    var path: String
    var size: CGFloat
    var theme: Theme

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(theme.surface2)
            if let url = imageURL {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Image(systemName: "music.note")
                            .font(.system(size: size * 0.34, weight: .medium))
                            .foregroundStyle(theme.muted)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.34, weight: .medium))
                    .foregroundStyle(theme.muted)
            }
        }
        .frame(width: size, height: size)
    }

    private var imageURL: URL? {
        guard !path.isEmpty else { return nil }
        if path.hasPrefix("http") { return URL(string: path) }
        if FileManager.default.fileExists(atPath: path) { return URL(fileURLWithPath: path) }
        return nil
    }
}

struct TrackRow: View {
    var track: Track
    var theme: Theme
    var isCurrent: Bool
    var isFavorite: Bool
    var onFavorite: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(path: track.artwork, size: 46, theme: theme)
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isCurrent ? theme.red : theme.text)
                    .lineLimit(1)
                Text(track.subtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Button(action: onFavorite) {
                Image(systemName: isFavorite ? "heart.fill" : "heart")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isFavorite ? theme.red : theme.muted)
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

struct HitRow: View {
    var hit: Hit
    var theme: Theme
    var onPlay: () -> Void
    var onSave: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(path: hit.artwork, size: 46, theme: theme)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(hit.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(theme.text)
                        .lineLimit(1)
                    if hit.isPreview {
                        Text("PREVIEW")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(theme.cyan)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(theme.cyan.opacity(0.13))
                            .clipShape(Capsule())
                    }
                }
                Text(hit.subtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if hit.canPlay {
                Button(action: onPlay) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(theme.text)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
            }
            if hit.canSave {
                Button(action: onSave) {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(theme.red)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }
}

struct EmptyState: View {
    var icon: String
    var title: String
    var message: String
    var theme: Theme

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 40, weight: .medium))
                .foregroundStyle(theme.red)
                .padding(.bottom, 4)
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.text)
            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(theme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }
}

struct Card<Content: View>: View {
    var theme: Theme
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(16)
            .background(theme.surface2)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var theme: Theme
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(theme.red.opacity(configuration.isPressed ? 0.75 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

struct GhostButtonStyle: ButtonStyle {
    var theme: Theme
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(theme.text)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(theme.surface2.opacity(configuration.isPressed ? 0.7 : 1))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(theme.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

struct ToastView: View {
    var message: String
    var theme: Theme

    var body: some View {
        Text(message)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(theme.text)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .background(theme.surface2)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(theme.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.horizontal, 24)
            .shadow(color: Color.black.opacity(0.3), radius: 12, y: 6)
    }
}
