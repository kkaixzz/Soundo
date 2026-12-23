import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var library: LocalFilesSource
    @EnvironmentObject private var auth: SoundCloudAuth

    @Binding var searchText: String
    @State private var online: [OnlineResults] = []
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var reload = 0

    private struct OnlineResults: Identifiable {
        let id: TrackSource
        let name: String
        let tracks: [TrackModel]
    }

    private struct SearchKey: Equatable {
        let query: String
        let connected: Bool
        let reload: Int
    }

    private var query: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Search").font(.system(size: 30, weight: .bold))
            field
            if query.isEmpty {
                StateMessage(
                    symbol: "magnifyingglass",
                    title: "Search your music",
                    message: auth.isConnected
                        ? "Search SoundCloud and your imported files."
                        : "SoundCloud isn't connected, so search covers your imported files."
                )
                Spacer()
            } else {
                results
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .task(id: SearchKey(query: query, connected: auth.isConnected, reload: reload)) {
            await searchOnline()
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.45))
            TextField("Tracks or artists", text: $searchText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.35))
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(14).background(SoundoStyle.panel, in: RoundedRectangle(cornerRadius: 13))
    }

    private var results: some View {
        let local = library.matches(query)
        let hasOnline = online.contains { !$0.tracks.isEmpty }
        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                if !local.isEmpty {
                    SectionTitle(title: "On this iPhone")
                    TrackList(tracks: local)
                }
                ForEach(online) { group in
                    if !group.tracks.isEmpty {
                        SectionTitle(title: group.name)
                        TrackList(tracks: group.tracks)
                    }
                }
                if isSearching {
                    ProgressView("Searching…").frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                if let errorMessage {
                    StateMessage(
                        symbol: "exclamationmark.triangle",
                        title: "Search failed",
                        message: errorMessage,
                        actionTitle: "Try again",
                        action: { reload += 1 }
                    )
                } else if !isSearching && local.isEmpty && !hasOnline {
                    StateMessage(
                        symbol: "questionmark.circle",
                        title: "No results",
                        message: auth.isConnected
                            ? "Nothing matched \"\(query)\"."
                            : "None of your imported files matched. SoundCloud isn't connected."
                    )
                }
                if !auth.isConnected && !local.isEmpty {
                    Text("SoundCloud isn't connected. Showing imported files only.")
                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
                }
            }
            .padding(.bottom, 18)
        }
    }

    private func searchOnline() async {
        online = []
        errorMessage = nil
        isSearching = false
        let text = query
        let sources = app.onlineSearchSources
        guard !text.isEmpty, !sources.isEmpty else { return }

        isSearching = true
        // Wait for typing to pause.
        try? await Task.sleep(for: .milliseconds(350))
        if Task.isCancelled { return }

        var found: [OnlineResults] = []
        for source in sources {
            do {
                let tracks = try await source.searchTracks(text)
                found.append(OnlineResults(id: source.sourceID, name: source.displayName, tracks: tracks))
            } catch {
                if Task.isCancelled { return }
                errorMessage = "\(source.displayName): \(error.localizedDescription)"
            }
        }
        if Task.isCancelled { return }
        online = found
        isSearching = false
    }
}
