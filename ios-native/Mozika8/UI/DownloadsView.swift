import SwiftUI

struct DownloadsView: View {
    var theme: Theme
    @ObservedObject private var downloads = Downloads.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Downloads")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(theme.text)
                Text("Saved to Files → On My iPhone → MOZIKA 8")
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.muted)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)

            HStack(spacing: 8) {
                Button("Clear finished") { downloads.clearFinished() }
                    .buttonStyle(GhostButtonStyle(theme: theme))
                Spacer()
                Text("\(downloads.jobs.filter { $0.status == .done }.count) saved")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.muted)
            }
            .padding(.horizontal, 20)

            if downloads.jobs.isEmpty {
                EmptyState(icon: "arrow.down.circle",
                           title: "No downloads yet",
                           message: "Save an official preview or a direct audio link from Search.",
                           theme: theme)
                Spacer()
            } else {
                List {
                    ForEach(downloads.jobs) { job in
                        HStack(spacing: 12) {
                            ArtworkView(path: job.artwork, size: 44, theme: theme)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(job.title.isEmpty ? "Untitled" : job.title)
                                    .font(.system(size: 14.5, weight: .semibold))
                                    .foregroundStyle(theme.text)
                                    .lineLimit(1)
                                Text(job.message)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(job.status == .failed ? theme.red : theme.muted)
                                    .lineLimit(1)
                                if job.isActive {
                                    ProgressView(value: job.progress)
                                        .tint(theme.red)
                                        .padding(.top, 3)
                                }
                            }
                            Spacer(minLength: 4)
                            Image(systemName: icon(for: job.status))
                                .foregroundStyle(job.status == .done ? theme.red : theme.muted)
                        }
                        .listRowBackground(theme.bg)
                        .listRowSeparatorTint(theme.border)
                        .swipeActions {
                            if job.status == .done {
                                Button(role: .destructive) {
                                    downloads.clearFinished()
                                } label: {
                                    Label("Clear", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(theme.bg)
            }
        }
        .background(theme.bg)
    }

    private func icon(for status: DownloadJob.Status) -> String {
        switch status {
        case .done: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle"
        case .running: return "arrow.down.circle"
        case .queued: return "clock"
        }
    }
}
