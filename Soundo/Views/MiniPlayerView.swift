import SwiftUI

/// The bar above the tab bar.
struct MiniPlayerView: View {
    @EnvironmentObject private var player: PlayerController
    @ObservedObject var progress: PlaybackProgress
    let open: () -> Void

    var body: some View {
        if let track = player.current {
            HStack(spacing: 11) {
                Button(action: open) {
                    HStack(spacing: 11) {
                        ArtworkView(track: track, size: 42)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(track.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                            Text(player.errorMessage ?? track.artist)
                                .font(.system(size: 10))
                                .foregroundStyle(player.errorMessage == nil ? Color.white.opacity(0.48) : Color.red)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 8)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button { player.togglePlayPause() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 16))
                        .frame(width: 36, height: 42)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play")

                Button { player.next() } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 14))
                        .frame(width: 32, height: 42)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Next track")
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(SoundoStyle.panel)
            .overlay(alignment: .bottom) { progressLine }
        }
    }

    private var progressLine: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(SoundoStyle.orange)
                .frame(width: proxy.size.width * fraction, height: 2)
        }
        .frame(height: 2)
    }

    private var fraction: CGFloat {
        guard progress.duration > 0 else { return 0 }
        return CGFloat(min(max(progress.elapsed / progress.duration, 0), 1))
    }
}
