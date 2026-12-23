import SwiftUI

struct NowPlayingView: View {
    let track: Track
    @Environment(\.dismiss) private var dismiss
    @State private var isPlaying = false
    @State private var progress = 0.28

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: { Image(systemName: "chevron.down").font(.system(size: 17, weight: .semibold)) }
                Spacer()
                Text("NOW PLAYING").font(.system(size: 10, weight: .bold)).tracking(1.7).foregroundStyle(.white.opacity(0.5))
                Spacer()
                Image(systemName: "ellipsis")
            }
            .foregroundStyle(.white).padding(.horizontal, 24).padding(.top, 18)

            Spacer()
            ArtworkView(track: track, size: 270)
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .shadow(color: .black.opacity(0.35), radius: 24, y: 14)
            VStack(spacing: 6) {
                Text(track.title).font(.system(size: 23, weight: .bold))
                Text(track.artist).font(.system(size: 13)).foregroundStyle(.white.opacity(0.5))
            }.padding(.top, 28)
            Spacer()
            VStack(spacing: 8) {
                Slider(value: $progress).tint(SoundoStyle.orange)
                HStack {
                    Text("Preview")
                    Spacer()
                    Text(track.duration)
                }.font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.4))
            }.padding(.horizontal, 25)
            HStack(spacing: 35) {
                Image(systemName: "shuffle").foregroundStyle(.white.opacity(0.4))
                Image(systemName: "backward.end.fill").font(.system(size: 22))
                Button { isPlaying.toggle() } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 24, weight: .bold)).foregroundStyle(.black)
                        .frame(width: 64, height: 64).background(.white, in: Circle())
                }
                Image(systemName: "forward.end.fill").font(.system(size: 22))
                Image(systemName: "repeat").foregroundStyle(.white.opacity(0.4))
            }.foregroundStyle(.white).padding(.top, 23)
            Text("Player UI preview only — no audio source is connected.")
                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.35))
                .multilineTextAlignment(.center).padding(.top, 25).padding(.bottom, 25)
        }
        .background(SoundoStyle.background.ignoresSafeArea())
    }
}
