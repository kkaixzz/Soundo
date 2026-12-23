import SwiftUI

/// One Library screen: imported files, a section, a playlist or an artist.
struct LibraryDetailView: View {
    @EnvironmentObject private var library: LocalFilesSource
    @EnvironmentObject private var auth: SoundCloudAuth

    let route: LibraryRoute
    /// The online account whose library is shown.
    let remote: any MusicSource
    let open: (LibraryRoute) -> Void
    let back: () -> Void
    let importFiles: () -> Void

    @State private var state: LoadState = .loading
    @State private var reload = 0

    private enum LoadState {
        case loading
        case loaded(LibraryContent)
        case failed(String)
    }

    private struct LoadKey: Equatable {
        let connected: Bool
        let reload: Int
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Button(action: back) {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                        Text("Back")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SoundoStyle.orange)
                }
                Text(title).font(.system(size: 30, weight: .bold))
                content
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task(id: LoadKey(connected: auth.isConnected, reload: reload)) {
            await load()
        }
    }

    private var title: String {
        switch route {
        case .files: return "On this iPhone"
        case .section(let section): return section.title
        case .playlist(let playlist): return playlist.title
        case .artist(let artist): return artist.name
        }
    }

    @ViewBuilder
    private var content: some View {
        switch route {
        case .files:
            files
        case .section(.liked):
            liked
        case .section(let section):
            if auth.isConnected {
                remoteContent
            } else {
                notConnected(section)
            }
        case .playlist, .artist:
            if auth.isConnected {
                remoteContent
            } else {
                StateMessage(symbol: "cloud", title: "SoundCloud isn't connected", message: "Connect SoundCloud to see this.")
            }
        }
    }

    @ViewBuilder
    private var files: some View {
        if library.records.isEmpty {
            StateMessage(
                symbol: "music.note",
                title: "No files yet",
                message: "Import audio files you have the right to use. They're copied into Soundo and play offline."
            )
        } else {
            TrackList(tracks: library.tracks)
        }
        ImportButton(isImporting: library.isImporting, action: importFiles)
    }

    @ViewBuilder
    private var liked: some View {
        let local = library.likedTracks
        if !local.isEmpty {
            SectionTitle(title: "From your files")
            TrackList(tracks: local)
        }
        if auth.isConnected {
            SectionTitle(title: remote.displayName)
            remoteContent
        } else if local.isEmpty {
            StateMessage(
                symbol: "heart",
                title: "No liked tracks yet",
                message: "Like an imported file from its ••• menu. SoundCloud isn't connected, so SoundCloud likes don't show."
            )
        } else {
            Text("SoundCloud isn't connected.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.4))
        }
    }

    private func notConnected(_ section: LibrarySection) -> some View {
        StateMessage(
            symbol: section.symbol,
            title: "SoundCloud isn't connected",
            message: section == .uploads
                ? "Uploads come from a SoundCloud profile. Your imported files are under On this iPhone."
                : "\(section.title) come from a SoundCloud account, so there's nothing to show yet."
        )
    }

    @ViewBuilder
    private var remoteContent: some View {
        switch state {
        case .loading:
            ProgressView("Loading…").frame(maxWidth: .infinity).padding(.vertical, 30)
        case .failed(let message):
            StateMessage(
                symbol: "exclamationmark.triangle",
                title: "Couldn't load",
                message: message,
                actionTitle: "Try again",
                action: { reload += 1 }
            )
        case .loaded(let content):
            if content.isEmpty {
                StateMessage(symbol: "tray", title: "Nothing here yet", message: "This list is empty.")
            } else {
                list(content)
            }
        }
    }

    @ViewBuilder
    private func list(_ content: LibraryContent) -> some View {
        switch content {
        case .tracks(let tracks):
            TrackList(tracks: tracks)
        case .playlists(let playlists):
            ForEach(playlists) { playlist in
                LibraryRow(
                    title: playlist.title,
                    subtitle: playlist.trackCount == 1 ? "1 track" : "\(playlist.trackCount) tracks",
                    symbol: "music.note.list",
                    artworkURL: playlist.artworkURL
                ) {
                    open(.playlist(playlist))
                }
            }
        case .artists(let artists):
            ForEach(artists) { artist in
                LibraryRow(title: artist.name, subtitle: "Artist", symbol: "person", artworkURL: artist.avatarURL) {
                    open(.artist(artist))
                }
            }
        }
    }

    private func load() async {
        guard auth.isConnected, route != .files else { return }
        state = .loading
        do {
            let content: LibraryContent
            switch route {
            case .files:
                return
            case .section(let section):
                content = try await remote.librarySection(section)
            case .playlist(let playlist):
                content = .tracks(try await remote.tracks(in: playlist))
            case .artist(let artist):
                content = .tracks(try await remote.tracks(by: artist))
            }
            if Task.isCancelled { return }
            state = .loaded(content)
        } catch {
            if Task.isCancelled { return }
            state = .failed(error.localizedDescription)
        }
    }
}
