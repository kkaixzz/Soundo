import Foundation

enum LibrarySection: String, CaseIterable, Hashable {
    case liked, playlists, following, uploads

    var title: String {
        switch self {
        case .liked: return "Liked tracks"
        case .playlists: return "Playlists"
        case .following: return "Following"
        case .uploads: return "Your uploads"
        }
    }

    var subtitle: String {
        switch self {
        case .liked: return "Your saved music"
        case .playlists: return "Your collections"
        case .following: return "Artists you follow"
        case .uploads: return "Tracks on your profile"
        }
    }

    var symbol: String {
        switch self {
        case .liked: return "heart.fill"
        case .playlists: return "music.note.list"
        case .following: return "person.2"
        case .uploads: return "arrow.up.circle"
        }
    }
}

struct PlaylistModel: Identifiable, Hashable {
    let id: String
    var title: String
    var trackCount: Int
    var artworkURL: URL?
    var permalinkURL: URL?
}

struct ArtistModel: Identifiable, Hashable {
    let id: String
    var name: String
    var avatarURL: URL?
    var permalinkURL: URL?
}

enum LibraryContent {
    case tracks([TrackModel])
    case playlists([PlaylistModel])
    case artists([ArtistModel])

    var isEmpty: Bool {
        switch self {
        case .tracks(let items): return items.isEmpty
        case .playlists(let items): return items.isEmpty
        case .artists(let items): return items.isEmpty
        }
    }
}

/// How a source wants a track to be played.
enum TrackPlayback: Equatable {
    /// Audio that Soundo's own player (AVPlayer) opens.
    case stream(URL)
    /// A provider's embeddable web player for this page. Audio stays inside
    /// that player; nothing is downloaded. Not implemented yet.
    case embed(URL)
}

/// What a source is able to do. The UI only asks for what is listed.
struct SourceCapabilities: OptionSet {
    let rawValue: Int

    static let search = SourceCapabilities(rawValue: 1 << 0)
    static let trending = SourceCapabilities(rawValue: 1 << 1)
    static let trackDetail = SourceCapabilities(rawValue: 1 << 2)
    static let library = SourceCapabilities(rawValue: 1 << 3)
    /// Turns a pasted track or playlist link into tracks.
    static let links = SourceCapabilities(rawValue: 1 << 4)
}

enum MusicSourceError: LocalizedError {
    case notConnected
    case unsupported
    case fileMissing
    case notPlayable
    case unavailable(String)
    case server(Int)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .notConnected: return "SoundCloud isn't connected."
        case .unsupported: return "This source can't do that."
        case .fileMissing: return "The audio file is missing. Import it again."
        case .notPlayable: return "This track can't be streamed here."
        case .unavailable(let reason): return reason
        case .server(429): return "The rate limit was reached. Try again later."
        case .server(let code): return "The server returned an error (\(code))."
        case .invalidResponse: return "The server sent a response Soundo couldn't read."
        }
    }
}

/// Anything that can supply music. A new source conforms to this, says what it
/// can do in `capabilities`, and overrides only those methods.
@MainActor
protocol MusicSource: AnyObject {
    var sourceID: TrackSource { get }
    var displayName: String { get }
    /// False when the source can't be used (not configured or not signed in).
    var isAvailable: Bool { get }
    var capabilities: SourceCapabilities { get }

    func searchTracks(_ query: String) async throws -> [TrackModel]
    func trendingTracks() async throws -> [TrackModel]
    func trackDetail(id: String) async throws -> TrackModel
    func tracks(fromLink url: URL) async throws -> [TrackModel]

    /// A direct audio URL, for sources that stream into AVPlayer.
    func streamURL(for track: TrackModel) async throws -> URL
    /// Defaults to `.stream(streamURL(for:))`. Embed-based sources override it.
    func playback(for track: TrackModel) async throws -> TrackPlayback

    func librarySection(_ section: LibrarySection) async throws -> LibraryContent
    func tracks(in playlist: PlaylistModel) async throws -> [TrackModel]
    func tracks(by artist: ArtistModel) async throws -> [TrackModel]
}

extension MusicSource {
    func searchTracks(_ query: String) async throws -> [TrackModel] { throw MusicSourceError.unsupported }
    func trendingTracks() async throws -> [TrackModel] { throw MusicSourceError.unsupported }
    func trackDetail(id: String) async throws -> TrackModel { throw MusicSourceError.unsupported }
    func tracks(fromLink url: URL) async throws -> [TrackModel] { throw MusicSourceError.unsupported }
    func streamURL(for track: TrackModel) async throws -> URL { throw MusicSourceError.unsupported }

    func playback(for track: TrackModel) async throws -> TrackPlayback {
        .stream(try await streamURL(for: track))
    }

    func librarySection(_ section: LibrarySection) async throws -> LibraryContent { throw MusicSourceError.unsupported }
    func tracks(in playlist: PlaylistModel) async throws -> [TrackModel] { throw MusicSourceError.unsupported }
    func tracks(by artist: ArtistModel) async throws -> [TrackModel] { throw MusicSourceError.unsupported }
}
