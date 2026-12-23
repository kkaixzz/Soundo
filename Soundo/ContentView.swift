import SwiftUI

private enum SoundoStyle {
    static let background = Color(red: 0.035, green: 0.039, blue: 0.047)
    static let panel = Color(red: 0.10, green: 0.105, blue: 0.12)
    static let orange = Color(red: 1.0, green: 0.39, blue: 0.16)
}

struct ContentView: View {
    @State private var tab = 0
    @State private var currentTrack = Track.previews[0]
    @State private var showingPlayer = false
    @State private var searchText = ""

    var body: some View {
        VStack(spacing: 0) {
            header
            Group {
                switch tab {
                case 1: searchPage
                case 2: libraryPage
                default: homePage
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            miniPlayer
            tabBar
        }
        .background(SoundoStyle.background.ignoresSafeArea())
        .sheet(isPresented: $showingPlayer) {
            NowPlayingView(track: currentTrack)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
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
            Image(systemName: "slider.horizontal.3")
                .foregroundStyle(.white.opacity(0.65))
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 18)
    }

    private var homePage: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 23) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("YOUR MUSIC").font(.system(size: 10, weight: .bold)).tracking(2).foregroundStyle(SoundoStyle.orange)
                    Text("Good evening").font(.system(size: 30, weight: .bold))
                    Text("Just the music. Nothing extra.").font(.system(size: 14)).foregroundStyle(.white.opacity(0.5))
                }
                connectCard
                VStack(alignment: .leading, spacing: 13) {
                    HStack {
                        Text("Recently played").font(.system(size: 18, weight: .bold))
                        Spacer()
                        Text("PREVIEW").font(.system(size: 9, weight: .bold)).tracking(1.2).foregroundStyle(.white.opacity(0.35))
                    }
                    ForEach(Track.previews) { track in
                        Button {
                            currentTrack = track
                            showingPlayer = true
                        } label: {
                            TrackRow(track: track)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("Sample tracks are placeholders. No audio is streamed in this build.")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.32))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
        }
    }

    private var connectCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "cloud").font(.system(size: 18, weight: .semibold))
                Spacer()
                Text("SOUNDCLOUD").font(.system(size: 9, weight: .bold)).tracking(1.5).foregroundStyle(.white.opacity(0.55))
            }
            Text("Your library, one tap away").font(.system(size: 20, weight: .bold))
            Text("Account connection is not enabled yet. SoundCloud API approval and a registered client are required before sign-in and library sync can be added.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
            Link(destination: URL(string: "https://soundcloud.com/you")!) {
                HStack(spacing: 7) {
                    Text("Open SoundCloud")
                    Image(systemName: "arrow.up.right")
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.black)
                .padding(.horizontal, 15).padding(.vertical, 10)
                .background(SoundoStyle.orange, in: Capsule())
            }
        }
        .padding(18)
        .background(
            LinearGradient(colors: [Color(red: 0.22, green: 0.13, blue: 0.10), Color(red: 0.12, green: 0.10, blue: 0.10)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 20)
        )
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.07), lineWidth: 1))
    }

    private var searchPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Search").font(.system(size: 30, weight: .bold))
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.45))
                TextField("Tracks, artists, playlists", text: $searchText)
                    .textInputAutocapitalization(.never)
            }
            .padding(14).background(SoundoStyle.panel, in: RoundedRectangle(cornerRadius: 13))
            Text("Search will connect to SoundCloud when API access is configured.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
            Spacer()
        }
        .padding(20)
    }

    private var libraryPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Library").font(.system(size: 30, weight: .bold))
                LibraryRow(title: "Liked tracks", subtitle: "Your saved music", symbol: "heart.fill")
                LibraryRow(title: "Playlists", subtitle: "Your collections", symbol: "music.note.list")
                LibraryRow(title: "Following", subtitle: "Artists you follow", symbol: "person.2")
                LibraryRow(title: "Your uploads", subtitle: "Tracks on your profile", symbol: "arrow.up.circle")
                Text("Your SoundCloud library is not connected in this build.")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.4))
            }.padding(20)
        }
    }

    private var miniPlayer: some View {
        Button { showingPlayer = true } label: {
            HStack(spacing: 11) {
                ArtworkView(track: currentTrack, size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text(currentTrack.title).font(.system(size: 12, weight: .semibold))
                    Text(currentTrack.artist).font(.system(size: 10)).foregroundStyle(.white.opacity(0.48))
                }
                Spacer()
                Image(systemName: "play.fill").font(.system(size: 16)).padding(.trailing, 5)
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(SoundoStyle.panel)
        }
        .buttonStyle(.plain)
    }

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
        Button { tab = index } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 18, weight: .semibold))
                Text(title).font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(tab == index ? SoundoStyle.orange : .white.opacity(0.42))
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

private struct TrackRow: View {
    let track: Track
    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(track: track, size: 50)
            VStack(alignment: .leading, spacing: 4) {
                Text(track.title).font(.system(size: 13, weight: .semibold))
                Text(track.artist).font(.system(size: 11)).foregroundStyle(.white.opacity(0.48))
            }
            Spacer()
            Text(track.duration).font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.35))
            Image(systemName: "ellipsis").foregroundStyle(.white.opacity(0.5))
        }
    }
}

struct ArtworkView: View {
    let track: Track
    let size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11).fill(color.opacity(0.28))
            Image(systemName: track.symbol)
                .font(.system(size: size * 0.35, weight: .medium))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(.white.opacity(0.06), lineWidth: 1))
    }

    private var color: Color {
        switch track.color {
        case "purple": return .purple
        case "orange": return .orange
        case "blue": return .blue
        default: return .pink
        }
    }
}

private struct LibraryRow: View {
    let title: String
    let subtitle: String
    let symbol: String

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: symbol).foregroundStyle(SoundoStyle.orange)
                .frame(width: 46, height: 46)
                .background(SoundoStyle.orange.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(subtitle).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.3))
        }
    }
}
