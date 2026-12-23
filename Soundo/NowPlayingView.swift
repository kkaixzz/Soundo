import SwiftUI

struct NowPlayingView: View {
    @EnvironmentObject private var player: PlayerController
    @EnvironmentObject private var library: LocalFilesSource
    @ObservedObject var progress: PlaybackProgress
    @Environment(\.dismiss) private var dismiss
    @State private var scrubValue: Double = 0
    @State private var isScrubbing = false
    @State private var showingQueue = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            if let track = player.current {
                Spacer()
                artwork(for: track)
                titleBlock(for: track)
                Spacer()
                scrubber
                controls
                footer(for: track)
            } else {
                Spacer()
                StateMessage(symbol: "music.note", title: "Nothing playing", message: "Pick a track to start listening.")
                Spacer()
            }
        }
        .background(SoundoStyle.background.ignoresSafeArea())
        .sheet(isPresented: $showingQueue) {
            QueueView()
        }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down").font(.system(size: 17, weight: .semibold))
                    .frame(width: 34, height: 34)
            }
            .accessibilityLabel("Close player")
            Spacer()
            Text("NOW PLAYING").font(.system(size: 10, weight: .bold)).tracking(1.7).foregroundStyle(.white.opacity(0.5))
            Spacer()
            Button { showingQueue = true } label: {
                Image(systemName: "list.bullet").font(.system(size: 17, weight: .semibold))
                    .frame(width: 34, height: 34)
            }
            .accessibilityLabel("Queue")
        }
        .foregroundStyle(.white).padding(.horizontal, 20).padding(.top, 18)
    }

    private func artwork(for track: TrackModel) -> some View {
        ViewThatFits {
            ArtworkView(track: track, size: 270)
                .clipShape(RoundedRectangle(cornerRadius: 24))
            ArtworkView(track: track, size: 160)
                .clipShape(RoundedRectangle(cornerRadius: 24))
            EmptyView()
        }
        .shadow(color: .black.opacity(0.35), radius: 24, y: 14)
    }

    private func titleBlock(for track: TrackModel) -> some View {
        VStack(spacing: 6) {
            Text(track.title).font(.system(size: 23, weight: .bold))
                .multilineTextAlignment(.center).lineLimit(2)
            Text(track.artist).font(.system(size: 13)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
            if track.source == .local {
                Button { library.toggleLike(track.id) } label: {
                    Image(systemName: library.isLiked(track.id) ? "heart.fill" : "heart")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(library.isLiked(track.id) ? SoundoStyle.orange : .white.opacity(0.5))
                        .frame(width: 40, height: 34)
                }
                .accessibilityLabel(library.isLiked(track.id) ? "Remove like" : "Like")
            }
        }
        .padding(.top, 28)
        .padding(.horizontal, 25)
    }

    private var scrubber: some View {
        VStack(spacing: 8) {
            Slider(value: position, in: 0...max(progress.duration, 1)) { editing in
                if editing {
                    scrubValue = progress.elapsed
                    isScrubbing = true
                } else {
                    player.seek(to: scrubValue)
                    isScrubbing = false
                }
            }
            .tint(SoundoStyle.orange)
            .disabled(progress.duration <= 0)
            HStack {
                Text(TrackModel.timeText(isScrubbing ? scrubValue : progress.elapsed))
                Spacer()
                if player.isBuffering {
                    ProgressView().controlSize(.mini)
                    Spacer()
                }
                Text(TrackModel.timeText(progress.duration))
            }
            .font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.4))
        }
        .padding(.horizontal, 25)
    }

    private var position: Binding<Double> {
        Binding(
            get: { isScrubbing ? scrubValue : min(progress.elapsed, max(progress.duration, 1)) },
            set: { value in
                if isScrubbing {
                    scrubValue = value
                } else {
                    player.seek(to: value)
                }
            }
        )
    }

    private var controls: some View {
        HStack(spacing: 35) {
            Button { player.toggleShuffle() } label: {
                Image(systemName: "shuffle")
                    .foregroundStyle(player.isShuffled ? SoundoStyle.orange : .white.opacity(0.4))
            }
            .accessibilityLabel(player.isShuffled ? "Shuffle on" : "Shuffle off")
            Button { player.previous() } label: {
                Image(systemName: "backward.end.fill").font(.system(size: 22))
            }
            .accessibilityLabel("Previous track")
            Button { player.togglePlayPause() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 24, weight: .bold)).foregroundStyle(.black)
                    .frame(width: 64, height: 64).background(.white, in: Circle())
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            Button { player.next() } label: {
                Image(systemName: "forward.end.fill").font(.system(size: 22))
            }
            .accessibilityLabel("Next track")
            Button { player.cycleRepeat() } label: {
                Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                    .foregroundStyle(player.repeatMode == .off ? .white.opacity(0.4) : SoundoStyle.orange)
            }
            .accessibilityLabel("Repeat \(player.repeatMode.rawValue)")
        }
        .foregroundStyle(.white).padding(.top, 23)
    }

    private func footer(for track: TrackModel) -> some View {
        VStack(spacing: 6) {
            if let message = player.errorMessage {
                Text(message).foregroundStyle(.red)
            }
            if track.source == .soundcloud {
                Text("Uploaded by \(track.uploader ?? track.artist) · SoundCloud")
                    .foregroundStyle(.white.opacity(0.45))
                if let link = track.permalinkURL {
                    Link("Open on SoundCloud", destination: link)
                        .foregroundStyle(SoundoStyle.orange)
                }
            } else {
                Text("Playing from your imported files").foregroundStyle(.white.opacity(0.35))
            }
        }
        .font(.system(size: 11))
        .multilineTextAlignment(.center)
        .padding(.horizontal, 25)
        .padding(.top, 25).padding(.bottom, 25)
    }
}
