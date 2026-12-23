import Foundation

/// Response shapes from the official OpenAPI description. Fields are optional
/// so that a missing value never breaks a whole list.
struct SCUser: Decodable {
    let urn: String?
    let username: String?
    let avatarUrl: String?
    let permalinkUrl: String?
}

struct SCTrack: Decodable {
    let urn: String?
    let title: String?
    let duration: Int?
    let artworkUrl: String?
    let permalinkUrl: String?
    let metadataArtist: String?
    let access: String?
    let user: SCUser?

    /// Nil for tracks that can't be identified or are blocked from streaming.
    var model: TrackModel? {
        guard let urn, access != "blocked" else { return nil }
        let uploader = user?.username
        return TrackModel(
            id: urn,
            source: .soundcloud,
            title: title ?? "Untitled",
            artist: metadataArtist?.nonBlank ?? uploader ?? "Unknown artist",
            uploader: uploader,
            artworkURL: (artworkUrl ?? user?.avatarUrl).flatMap { URL(string: $0) },
            duration: TimeInterval(duration ?? 0) / 1000,
            permalinkURL: permalinkUrl.flatMap { URL(string: $0) }
        )
    }
}

struct SCPlaylist: Decodable {
    let urn: String?
    let title: String?
    let trackCount: Int?
    let artworkUrl: String?
    let permalinkUrl: String?

    var model: PlaylistModel? {
        guard let urn else { return nil }
        return PlaylistModel(
            id: urn,
            title: title ?? "Untitled",
            trackCount: trackCount ?? 0,
            artworkURL: artworkUrl.flatMap { URL(string: $0) },
            permalinkURL: permalinkUrl.flatMap { URL(string: $0) }
        )
    }
}

extension SCUser {
    var model: ArtistModel? {
        guard let urn else { return nil }
        return ArtistModel(
            id: urn,
            name: username ?? "Unknown artist",
            avatarURL: avatarUrl.flatMap { URL(string: $0) },
            permalinkURL: permalinkUrl.flatMap { URL(string: $0) }
        )
    }
}

struct SCPage<Item: Decodable>: Decodable {
    let collection: [Item]
    let nextHref: String?
}

struct SCStreams: Decodable {
    let hlsAac160Url: String?
    let hlsMp3128Url: String?
    let previewMp3128Url: String?

    var best: String? { hlsAac160Url ?? hlsMp3128Url ?? previewMp3128Url }

    // Spelled out because automatic snake_case conversion is ambiguous
    // around digits.
    private enum CodingKeys: String, CodingKey {
        case hlsAac160Url = "hls_aac_160_url"
        case hlsMp3128Url = "hls_mp3_128_url"
        case previewMp3128Url = "preview_mp3_128_url"
    }
}

extension JSONDecoder {
    static var soundCloud: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }
}
