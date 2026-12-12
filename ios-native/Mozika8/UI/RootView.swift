import SwiftUI

struct RootView: View {
    @ObservedObject private var store = Store.shared
    @ObservedObject private var player = Player.shared
    @Environment(\.colorScheme) private var colorScheme

    @State private var tab = 0
    @State private var showPlayer = false

    private var theme: Theme {
        let dark = store.theme == "dark" || (store.theme == "system" && colorScheme == .dark)
        return Theme(dark: dark)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            theme.bg.ignoresSafeArea()

            TabView(selection: $tab) {
                LibraryView(theme: theme)
                    .tabItem { Label("Library", systemImage: "music.note.list") }
                    .tag(0)
                SearchView(theme: theme)
                    .tabItem { Label("Search", systemImage: "magnifyingglass") }
                    .tag(1)
                DownloadsView(theme: theme)
                    .tabItem { Label("Downloads", systemImage: "arrow.down.circle") }
                    .tag(2)
                PlaylistsView(theme: theme)
                    .tabItem { Label("Playlists", systemImage: "rectangle.stack") }
                    .tag(3)
                SettingsView(theme: theme)
                    .tabItem { Label("Settings", systemImage: "gearshape") }
                    .tag(4)
            }
            .tint(theme.red)

            VStack(spacing: 0) {
                if player.hasTrack {
                    MiniPlayer(theme: theme) { showPlayer = true }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 56)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if let toast = store.toast {
                    ToastView(message: toast, theme: theme)
                        .padding(.bottom, player.hasTrack ? 128 : 64)
                }
            }
            .animation(.spring(response: 0.32, dampingFraction: 0.86), value: player.hasTrack)
        }
        .sheet(isPresented: $showPlayer) {
            PlayerView(theme: theme)
        }
    }
}

struct MiniPlayer: View {
    var theme: Theme
    var onOpen: () -> Void
    @ObservedObject private var player = Player.shared

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(path: player.current?.artwork ?? "", size: 44, theme: theme)
            VStack(alignment: .leading, spacing: 2) {
                Text(player.current?.title ?? "Nothing playing")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(theme.text)
                    .lineLimit(1)
                Text(player.current?.artist.isEmpty == false ? player.current!.artist : "MOZIKA 8")
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button {
                player.toggle()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(theme.text)
                    .frame(width: 38, height: 38)
            }
            .buttonStyle(.plain)
            Button {
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.muted)
                    .frame(width: 34, height: 38)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(theme.surface2)
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(theme.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .shadow(color: Color.black.opacity(0.35), radius: 14, y: 6)
    }
}
