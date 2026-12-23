import SwiftUI
import UIKit

struct ArtworkView: View {
    let track: TrackModel
    let size: CGFloat

    var body: some View {
        RemoteArtwork(url: track.artworkURL, symbol: track.symbol, color: color, size: size)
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

/// An image from a file or the network, with a coloured symbol as fallback.
struct RemoteArtwork: View {
    let url: URL?
    let symbol: String
    let color: Color
    let size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11).fill(color.opacity(0.28))
            Image(systemName: symbol)
                .font(.system(size: size * 0.35, weight: .medium))
                .foregroundStyle(color)
            if let url {
                if url.isFileURL {
                    if let image = ImageCache.image(at: url) {
                        Image(uiImage: image).resizable().scaledToFill()
                    }
                } else {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Color.clear
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(.white.opacity(0.06), lineWidth: 1))
    }
}

@MainActor
private enum ImageCache {
    private static let cache = NSCache<NSURL, UIImage>()

    static func image(at url: URL) -> UIImage? {
        if let cached = cache.object(forKey: url as NSURL) { return cached }
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(image, forKey: url as NSURL)
        return image
    }
}

struct TrackList: View {
    @EnvironmentObject private var player: PlayerController
    let tracks: [TrackModel]

    var body: some View {
        LazyVStack(spacing: 13) {
            ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                TrackRow(track: track) {
                    player.play(tracks, startingAt: index)
                }
            }
        }
    }
}

struct TrackRow: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var player: PlayerController
    @EnvironmentObject private var library: LocalFilesSource
    @State private var confirmingDelete = false

    let track: TrackModel
    let onPlay: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onPlay) {
                HStack(spacing: 12) {
                    ArtworkView(track: track, size: 50)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(track.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(isCurrent ? SoundoStyle.orange : .white)
                            .lineLimit(1)
                        Text(track.artist)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.48))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Text(track.durationText)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.35))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                menuItems
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(width: 30, height: 40)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Track options")
        }
        .confirmationDialog("Delete \"\(track.title)\" from Soundo?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete file", role: .destructive) { app.deleteLocalTrack(track.id) }
        }
    }

    private var isCurrent: Bool { player.current?.id == track.id }

    @ViewBuilder
    private var menuItems: some View {
        Button { player.playNext(track) } label: {
            Label("Play next", systemImage: "text.insert")
        }
        Button { player.addToQueue(track) } label: {
            Label("Add to queue", systemImage: "text.append")
        }
        if track.source == .local {
            Button { library.toggleLike(track.id) } label: {
                Label(
                    library.isLiked(track.id) ? "Remove like" : "Like",
                    systemImage: library.isLiked(track.id) ? "heart.slash" : "heart"
                )
            }
            Button(role: .destructive) { confirmingDelete = true } label: {
                Label("Delete file", systemImage: "trash")
            }
        }
        if let link = track.permalinkURL {
            Link(destination: link) {
                Label("Open on SoundCloud", systemImage: "arrow.up.right")
            }
        }
    }
}

struct LibraryRow: View {
    let title: String
    let subtitle: String
    let symbol: String
    var artworkURL: URL?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                if let artworkURL {
                    RemoteArtwork(url: artworkURL, symbol: symbol, color: SoundoStyle.orange, size: 46)
                } else {
                    Image(systemName: symbol).foregroundStyle(SoundoStyle.orange)
                        .frame(width: 46, height: 46)
                        .background(SoundoStyle.orange.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Text(subtitle).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.3))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct SectionTitle: View {
    let title: String
    var badge: String?

    var body: some View {
        HStack {
            Text(title).font(.system(size: 18, weight: .bold))
            Spacer()
            if let badge {
                Text(badge).font(.system(size: 9, weight: .bold)).tracking(1.2).foregroundStyle(.white.opacity(0.35))
            }
        }
    }
}

struct CapsuleLabel: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: 7) {
            Text(title)
            Image(systemName: symbol)
        }
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(.black)
        .padding(.horizontal, 15).padding(.vertical, 10)
        .background(SoundoStyle.orange, in: Capsule())
    }
}

struct ImportButton: View {
    let isImporting: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isImporting {
                    ProgressView()
                    Text("Importing…")
                } else {
                    Image(systemName: "plus")
                    Text("Import audio files")
                }
            }
            .font(.system(size: 13, weight: .bold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(SoundoStyle.panel, in: RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isImporting)
    }
}

/// Empty, error and "not connected" states.
struct StateMessage: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(SoundoStyle.orange)
            Text(title).font(.system(size: 16, weight: .bold))
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.5))
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 15).padding(.vertical, 10)
                        .background(SoundoStyle.orange, in: Capsule())
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 12)
    }
}
