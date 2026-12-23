import SwiftUI

/// What is playing and what comes next.
struct QueueView: View {
    @EnvironmentObject private var player: PlayerController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Queue").font(.system(size: 24, weight: .bold))
                Spacer()
                Button("Done") { dismiss() }.font(.system(size: 14, weight: .bold))
            }
            .padding(20)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 13) {
                    if let current = player.queue.current {
                        SectionTitle(title: "Now playing")
                        row(current, highlighted: true)
                        SectionTitle(title: "Up next").padding(.top, 8)
                        if player.queue.upNext.isEmpty {
                            Text(player.repeatMode == .off ? "Nothing else in the queue." : "Repeat is on.")
                                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
                        } else {
                            ForEach(player.queue.upNext) { entry in
                                Button { player.jump(to: entry.id) } label: {
                                    row(entry, highlighted: false)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } else {
                        StateMessage(symbol: "list.bullet", title: "The queue is empty", message: "Play a track to fill it.")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
        .background(SoundoStyle.background.ignoresSafeArea())
    }

    private func row(_ entry: QueueEntry, highlighted: Bool) -> some View {
        HStack(spacing: 12) {
            ArtworkView(track: entry.track, size: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.track.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(highlighted ? SoundoStyle.orange : .white)
                    .lineLimit(1)
                Text(entry.track.artist).font(.system(size: 11)).foregroundStyle(.white.opacity(0.48)).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(entry.track.durationText)
                .font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.35))
        }
        .contentShape(Rectangle())
    }
}
