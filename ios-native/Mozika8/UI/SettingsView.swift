import SwiftUI

struct SettingsView: View {
    var theme: Theme
    @ObservedObject private var store = Store.shared
    @ObservedObject private var cloud = Cloud.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Settings")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(theme.text)
                    Text("Account, appearance and storage.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(theme.muted)
                }

                Text("ACCOUNT")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.muted)
                Card(theme: theme) {
                    Text(cloud.signedIn ? (cloud.email.isEmpty ? "Google account" : cloud.email) : "Local library")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(theme.text)
                    Text(cloud.signedIn
                         ? "Signed in. Only playlists, favorites and history sync."
                         : "Cloud sync is optional. The app works fully offline.")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.muted)
                    if Cloud.configured {
                        HStack(spacing: 8) {
                            if cloud.signedIn {
                                Button(cloud.syncing ? "Syncing…" : "Sync now") {
                                    Task { await cloud.syncNow() }
                                }
                                .buttonStyle(PrimaryButtonStyle(theme: theme))
                                .disabled(cloud.syncing)
                                Button("Sign out") { cloud.signOut() }
                                    .buttonStyle(GhostButtonStyle(theme: theme))
                            } else {
                                Button("Continue with Google") {
                                    Task { await cloud.signIn() }
                                }
                                .buttonStyle(PrimaryButtonStyle(theme: theme))
                            }
                        }
                        if store.lastSync > 0 {
                            Text("Last sync " + dateText(store.lastSync))
                                .font(.system(size: 11.5))
                                .foregroundStyle(theme.muted)
                        }
                    } else {
                        Text("Cloud sync is not configured in this build — MOZIKA 8 runs local-first.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(theme.muted)
                    }
                }

                Text("APPEARANCE")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.muted)
                Card(theme: theme) {
                    Picker("Theme", selection: Binding(
                        get: { store.theme },
                        set: { store.setTheme($0) }
                    )) {
                        Text("Dark").tag("dark")
                        Text("Light").tag("light")
                        Text("System").tag("system")
                    }
                    .pickerStyle(.segmented)
                }

                Text("STORAGE")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.muted)
                Card(theme: theme) {
                    row("Tracks", "\(store.tracks.count)")
                    row("Playlists", "\(store.playlists.count)")
                    row("Saved audio", sizeText(store.storageBytes()))
                    row("Files folder", "On My iPhone/MOZIKA 8")
                    Text("Audio files never leave this device. Only playlists, favorites and history are synced.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.muted)
                }

                Text("ABOUT")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.muted)
                Card(theme: theme) {
                    row("Version", "1.0.1")
                    row("Edition", "iOS · native")
                    Text("MOZIKA 8 plays and organizes audio you own. It saves direct audio links and official previews only, and never bypasses DRM or streaming protections.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.muted)
                }
            }
            .padding(20)
            .padding(.bottom, 120)
        }
        .background(theme.bg)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13.5))
                .foregroundStyle(theme.text)
            Spacer()
            Text(value)
                .font(.system(size: 13.5))
                .foregroundStyle(theme.muted)
        }
    }

    private func sizeText(_ bytes: Int64) -> String {
        if bytes >= 1_073_741_824 { return String(format: "%.2f GB", Double(bytes) / 1_073_741_824) }
        return String(format: "%.1f MB", Double(bytes) / 1_048_576)
    }

    private func dateText(_ millis: Double) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: millis / 1000))
    }
}
