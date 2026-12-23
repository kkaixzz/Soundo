import SwiftUI
import UniformTypeIdentifiers

enum SoundoStyle {
    static let background = Color(red: 0.035, green: 0.039, blue: 0.047)
    static let panel = Color(red: 0.10, green: 0.105, blue: 0.12)
    static let orange = Color(red: 1.0, green: 0.39, blue: 0.16)
}

/// Screens that can be opened from the Library tab.
enum LibraryRoute: Hashable {
    case files
    case section(LibrarySection)
    case playlist(PlaylistModel)
    case artist(ArtistModel)
}

struct ContentView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var player: PlayerController
    @EnvironmentObject private var library: LocalFilesSource
    @EnvironmentObject private var auth: SoundCloudAuth

    @State private var tab = 0
    @State private var libraryPath: [LibraryRoute] = []
    @State private var searchText = ""
    @State private var showingPlayer = false
    @State private var showingSettings = false
    @State private var showingImporter = false
    @State private var showingPreviewNotice = false
    @State private var importFailures: [String] = []

    var body: some View {
        VStack(spacing: 0) {
            header
            Group {
                switch tab {
                case 1:
                    SearchView(searchText: $searchText)
                case 2:
                    libraryPage
                default:
                    homePage
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if player.current != nil {
                MiniPlayerView(progress: player.progress) { showingPlayer = true }
            }
            tabBar
        }
        .background(SoundoStyle.background.ignoresSafeArea())
        .sheet(isPresented: $showingPlayer) {
            NowPlayingView(progress: player.progress)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.audio],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                Task { importFailures = await library.importFiles(urls) }
            case .failure(let error):
                importFailures = [error.localizedDescription]
            }
        }
        .alert("Some files weren't imported", isPresented: importFailed) {
            Button("OK") { importFailures = [] }
        } message: {
            Text(importFailures.joined(separator: "\n"))
        }
        .alert("Preview only", isPresented: $showingPreviewNotice) {
            Button("Import audio") { showingImporter = true }
            Button("OK", role: .cancel) {}
        } message: {
            Text("Sample tracks have no audio. Import your own files to play music.")
        }
    }

    private var importFailed: Binding<Bool> {
        Binding(get: { !importFailures.isEmpty }, set: { if !$0 { importFailures = [] } })
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 34, height: 34)
                .background(SoundoStyle.orange, in: RoundedRectangle(cornerRadius: 11))
            Text("soundo")
                .font(.system(size: 23, weight: .bold, design: .rounded))
            Spacer()
            Button {
                showingSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(width: 34, height: 34)
            }
            .accessibilityLabel("Settings")
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 18)
    }

    // MARK: - Home

    private var homePage: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 23) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("YOUR MUSIC").font(.system(size: 10, weight: .bold)).tracking(2).foregroundStyle(SoundoStyle.orange)
                    Text(greeting).font(.system(size: 30, weight: .bold))
                    Text("Just the music. Nothing extra.").font(.system(size: 14)).foregroundStyle(.white.opacity(0.5))
                }

                connectCard

                if !player.recentlyPlayed.isEmpty {
                    VStack(alignment: .leading, spacing: 13) {
                        SectionTitle(title: "Recently played")
                        TrackList(tracks: Array(player.recentlyPlayed.prefix(5)))
                    }
                }

                VStack(alignment: .leading, spacing: 13) {
                    SectionTitle(title: "On this iPhone", badge: library.records.isEmpty ? "PREVIEW · NO AUDIO" : nil)
                    if library.records.isEmpty {
                        previewRows
                        Text("Sample tracks are placeholders and can't play. Import your own audio files to listen.")
                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.32))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        TrackList(tracks: Array(library.tracks.prefix(6)))
                    }
                    ImportButton(isImporting: library.isImporting) { showingImporter = true }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
        }
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: return "Good morning"
        case 12..<18: return "Good afternoon"
        default: return "Good evening"
        }
    }

    private var previewRows: some View {
        ForEach(TrackModel.previews) { track in
            Button {
                showingPreviewNotice = true
            } label: {
                HStack(spacing: 12) {
                    ArtworkView(track: track, size: 50)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(track.title).font(.system(size: 13, weight: .semibold))
                        Text(track.artist).font(.system(size: 11)).foregroundStyle(.white.opacity(0.48))
                    }
                    Spacer()
                    Text("PREVIEW").font(.system(size: 9, weight: .bold)).tracking(1.2).foregroundStyle(.white.opacity(0.35))
                }
                .opacity(0.55)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var connectCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: auth.isConnected ? "cloud.fill" : "cloud").font(.system(size: 18, weight: .semibold))
                Spacer()
                Text("SOUNDCLOUD").font(.system(size: 9, weight: .bold)).tracking(1.5).foregroundStyle(.white.opacity(0.55))
            }
            Text(auth.isConnected ? "SoundCloud is connected" : "SoundCloud isn't connected")
                .font(.system(size: 20, weight: .bold))
            Text(connectCardDetail)
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                if auth.isConfigured && !auth.isConnected {
                    Button {
                        Task { await auth.connect() }
                    } label: {
                        CapsuleLabel(title: "Connect SoundCloud", symbol: "link")
                    }
                    .disabled(auth.isWorking)
                }
                Link(destination: URL(string: "https://soundcloud.com/you")!) {
                    CapsuleLabel(title: "Open SoundCloud", symbol: "arrow.up.right")
                }
            }
            if let message = auth.errorMessage {
                Text(message).font(.system(size: 11)).foregroundStyle(.red)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Color(red: 0.22, green: 0.13, blue: 0.10), Color(red: 0.12, green: 0.10, blue: 0.10)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 20)
        )
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.07), lineWidth: 1))
    }

    private var connectCardDetail: String {
        if auth.isConnected {
            return "Search and your SoundCloud library are available."
        }
        if auth.isConfigured {
            return "Sign in on SoundCloud's own page to search and see your library."
        }
        return "Account sign-in isn't available in this build. Your imported files play without it."
    }

    // MARK: - Library

    @ViewBuilder
    private var libraryPage: some View {
        if let route = libraryPath.last {
            LibraryDetailView(
                route: route,
                remote: app.soundCloud,
                open: { libraryPath.append($0) },
                back: { _ = libraryPath.popLast() },
                importFiles: { showingImporter = true }
            )
            .id(route)
        } else {
            libraryRoot
        }
    }

    private var libraryRoot: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Library").font(.system(size: 30, weight: .bold))
                LibraryRow(title: "On this iPhone", subtitle: fileCount(library.records.count), symbol: "iphone") {
                    libraryPath = [.files]
                }
                ForEach(LibrarySection.allCases, id: \.self) { section in
                    LibraryRow(title: section.title, subtitle: subtitle(for: section), symbol: section.symbol) {
                        libraryPath = [.section(section)]
                    }
                }
                ImportButton(isImporting: library.isImporting) { showingImporter = true }
                Text(auth.isConnected ? "SoundCloud is connected." : "SoundCloud isn't connected.")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.4))
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func fileCount(_ count: Int) -> String {
        switch count {
        case 0: return "No files yet"
        case 1: return "1 imported file"
        default: return "\(count) imported files"
        }
    }

    private func subtitle(for section: LibrarySection) -> String {
        if section == .liked {
            let count = library.likedTracks.count
            if count > 0 { return count == 1 ? "1 liked file" : "\(count) liked files" }
        }
        return section.subtitle
    }

    // MARK: - Tab bar

    private var tabBar: some View {
        HStack {
            tabButton("house.fill", "Home", 0)
            tabButton("magnifyingglass", "Search", 1)
            tabButton("books.vertical", "Library", 2)
        }
        .padding(.top, 11).padding(.bottom, 8)
        .background(.black.opacity(0.94))
    }

    private func tabButton(_ symbol: String, _ title: String, _ index: Int) -> some View {
        Button {
            if tab == index && index == 2 { libraryPath = [] }
            tab = index
        } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 18, weight: .semibold))
                Text(title).font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(tab == index ? SoundoStyle.orange : .white.opacity(0.42))
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
