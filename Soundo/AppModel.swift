import Foundation

/// Creates the music sources and the player and connects them.
@MainActor
final class AppModel: ObservableObject {
    let library: LocalFilesSource
    let auth: SoundCloudAuth
    let soundCloud: SoundCloudSource
    let player: PlayerController

    /// Every source. Search and playback work from this list, so a new source
    /// only has to be added here.
    let sources: [any MusicSource]

    init(library: LocalFilesSource? = nil) {
        // Keep streamed artwork and responses in memory only: SoundCloud's
        // API terms don't allow storing its content on disk.
        URLCache.shared = URLCache(memoryCapacity: 30_000_000, diskCapacity: 0)

        let library = library ?? LocalFilesSource()
        let auth = SoundCloudAuth()
        let soundCloud = SoundCloudSource(auth: auth)
        let sources: [any MusicSource] = [library, soundCloud]
        self.library = library
        self.auth = auth
        self.soundCloud = soundCloud
        self.sources = sources
        self.player = PlayerController { track in
            guard let source = sources.first(where: { $0.sourceID == track.source }) else {
                throw MusicSourceError.unavailable("Sample tracks have no audio.")
            }
            switch try await source.playback(for: track) {
            case .stream(let url):
                return url
            case .embed:
                throw MusicSourceError.unavailable("Embedded playback isn't available in this version.")
            }
        }
        player.restoreRecent(from: library.tracks)
    }

    /// Online sources that can be searched right now.
    var onlineSearchSources: [any MusicSource] {
        sources.filter { $0.sourceID != .local && $0.isAvailable && $0.capabilities.contains(.search) }
    }

    func deleteLocalTrack(_ id: String) {
        player.remove(trackID: id)
        library.delete(id)
    }
}
