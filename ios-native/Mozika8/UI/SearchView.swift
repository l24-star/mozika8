import SwiftUI

struct SearchView: View {
    var theme: Theme
    @ObservedObject private var player = Player.shared
    @ObservedObject private var store = Store.shared

    @State private var query = ""
    @State private var hits: [Hit] = []
    @State private var searching = false
    @State private var searched = false
    @State private var link = ""
    @State private var resolved: Hit?
    @State private var resolveError = ""
    @State private var resolving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Search")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(theme.text)
                Text("Find music and official previews. Direct audio links are supported.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.muted)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)

            HStack(spacing: 8) {
                TextField("Song, artist or album", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { Task { await search() } }
                    .font(.system(size: 14))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 11)
                    .background(theme.surface2)
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(theme.border, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                Button {
                    Task { await search() }
                } label: {
                    Text("Search")
                }
                .buttonStyle(PrimaryButtonStyle(theme: theme))
                .disabled(searching)
            }
            .padding(.horizontal, 20)

            if searching {
                HStack(spacing: 8) {
                    ProgressView().tint(theme.red)
                    Text("Searching official catalogs…")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.muted)
                }
                .padding(.horizontal, 20)
            }

            if searched && hits.isEmpty && !searching {
                EmptyState(icon: "magnifyingglass",
                           title: "No results",
                           message: "Try another spelling, or paste a link below.",
                           theme: theme)
            }

            List {
                ForEach(hits) { hit in
                    HitRow(hit: hit, theme: theme) {
                        player.playExternal(hit)
                    } onSave: {
                        Downloads.shared.enqueue(hit)
                        store.notify("Saving \(hit.title)…")
                    }
                    .listRowBackground(theme.bg)
                    .listRowSeparatorTint(theme.border)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(theme.bg)

            linkSection
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
        }
        .background(theme.bg)
    }

    private var linkSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PASTE A LINK")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(theme.muted)
                .padding(.leading, 2)

            HStack(spacing: 8) {
                TextField("https://…", text: $link)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .font(.system(size: 13))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 11)
                    .background(theme.surface2)
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(theme.border, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                Button {
                    Task { await resolve() }
                } label: {
                    if resolving { ProgressView().tint(.white) } else { Text("Resolve") }
                }
                .buttonStyle(GhostButtonStyle(theme: theme))
                .disabled(resolving)
            }

            if let hit = resolved {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        ArtworkView(path: hit.artwork, size: 46, theme: theme)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(hit.title.isEmpty ? "Web page" : hit.title)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(theme.text)
                                .lineLimit(1)
                            Text(hit.subtitle)
                                .font(.system(size: 11.5))
                                .foregroundStyle(theme.muted)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if hit.canPlay {
                            Button {
                                player.playExternal(hit)
                            } label: {
                                Image(systemName: "play.fill")
                                    .foregroundStyle(theme.text)
                                    .frame(width: 30, height: 30)
                            }
                            .buttonStyle(.plain)
                        }
                        if hit.canSave {
                            Button {
                                Downloads.shared.enqueue(hit)
                                store.notify("Saving \(hit.title)…")
                            } label: {
                                Image(systemName: "arrow.down.circle.fill")
                                    .foregroundStyle(theme.red)
                                    .frame(width: 30, height: 30)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if !hit.notice.isEmpty {
                        Text(hit.notice)
                            .font(.system(size: 11.5))
                            .foregroundStyle(theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if hit.isPreview {
                        Text("Plays and saves the official 30-second preview" +
                             (hit.fullText.isEmpty ? "" : " · full track \(hit.fullText) is not downloadable"))
                            .font(.system(size: 11))
                            .foregroundStyle(theme.cyan)
                    }
                }
                .padding(12)
                .background(theme.surface2)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            if !resolveError.isEmpty {
                Text(resolveError)
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.muted)
                    .padding(.horizontal, 2)
            }
        }
    }

    private func search() async {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        searching = true
        searched = true
        hits = await Catalog.shared.search(term)
        searching = false
    }

    private func resolve() async {
        resolving = true
        resolveError = ""
        let result = await Catalog.shared.resolve(link)
        resolved = result.hit
        resolveError = result.error
        resolving = false
    }
}
