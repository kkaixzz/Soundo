import Foundation

/// Official SoundCloud API (https://api.soundcloud.com). This is an inactive
/// scaffold: it does nothing without API credentials and a signed-in user, and
/// it has never been run against the live service.
@MainActor
final class SoundCloudSource: MusicSource {
    let sourceID = TrackSource.soundcloud
    let displayName = "SoundCloud"
    let capabilities: SourceCapabilities = [.search, .trackDetail, .library]
    var isAvailable: Bool { auth.isConnected }

    private let auth: SoundCloudAuth
    private let session = URLSession(configuration: .ephemeral)
    private static let base = "https://api.soundcloud.com"

    init(auth: SoundCloudAuth) {
        self.auth = auth
    }

    func searchTracks(_ query: String) async throws -> [TrackModel] {
        let page: SCPage<SCTrack> = try await get("/tracks", [
            "q": query,
            "access": "playable,preview",
            "limit": "30",
            "linked_partitioning": "true"
        ])
        return page.collection.compactMap(\.model)
    }

    func trackDetail(id: String) async throws -> TrackModel {
        let track: SCTrack = try await get("/tracks/\(encoded(id))", [:])
        guard let model = track.model else { throw MusicSourceError.notPlayable }
        return model
    }

    func librarySection(_ section: LibrarySection) async throws -> LibraryContent {
        let paging = ["limit": "50", "linked_partitioning": "true"]
        switch section {
        case .liked:
            let page: SCPage<SCTrack> = try await get("/me/likes/tracks", paging.merging(["access": "playable,preview"]) { $1 })
            return .tracks(page.collection.compactMap(\.model))
        case .playlists:
            let page: SCPage<SCPlaylist> = try await get("/me/playlists", paging.merging(["show_tracks": "false"]) { $1 })
            return .playlists(page.collection.compactMap(\.model))
        case .following:
            let page: SCPage<SCUser> = try await get("/me/followings", ["limit": "50"])
            return .artists(page.collection.compactMap(\.model))
        case .uploads:
            let page: SCPage<SCTrack> = try await get("/me/tracks", paging)
            return .tracks(page.collection.compactMap(\.model))
        }
    }

    func tracks(in playlist: PlaylistModel) async throws -> [TrackModel] {
        let page: SCPage<SCTrack> = try await get(
            "/playlists/\(encoded(playlist.id))/tracks",
            ["access": "playable,preview", "linked_partitioning": "true"]
        )
        return page.collection.compactMap(\.model)
    }

    func tracks(by artist: ArtistModel) async throws -> [TrackModel] {
        let page: SCPage<SCTrack> = try await get(
            "/users/\(encoded(artist.id))/tracks",
            ["access": "playable,preview", "limit": "50", "linked_partitioning": "true"]
        )
        return page.collection.compactMap(\.model)
    }

    /// Asks for the track's transcodings, then follows the chosen one only as
    /// far as its redirect so AVPlayer gets a URL it can open by itself.
    func streamURL(for track: TrackModel) async throws -> URL {
        let data = try await send(makeURL("/tracks/\(encoded(track.id))/streams", [:]))
        // SCStreams spells out its keys, so no snake_case conversion here.
        let streams = try JSONDecoder().decode(SCStreams.self, from: data)
        guard let best = streams.best, let url = URL(string: best) else {
            throw MusicSourceError.notPlayable
        }
        var request = URLRequest(url: url)
        request.setValue("OAuth \(try await auth.validAccessToken())", forHTTPHeaderField: "Authorization")
        let (_, response) = try await session.data(for: request, delegate: StopRedirect())
        guard let http = response as? HTTPURLResponse else { throw MusicSourceError.invalidResponse }
        if (300..<400).contains(http.statusCode),
           let location = http.value(forHTTPHeaderField: "Location"),
           let target = URL(string: location) {
            return target
        }
        if (200..<300).contains(http.statusCode) {
            throw MusicSourceError.unavailable("This stream format isn't supported yet.")
        }
        throw MusicSourceError.server(http.statusCode)
    }

    // MARK: - Requests

    private func encoded(_ urn: String) -> String {
        urn.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? urn
    }

    private func makeURL(_ path: String, _ query: [String: String]) throws -> URL {
        guard var components = URLComponents(string: Self.base + path) else {
            throw MusicSourceError.invalidResponse
        }
        if !query.isEmpty {
            components.queryItems = query.sorted { $0.key < $1.key }
                .map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = components.url else { throw MusicSourceError.invalidResponse }
        return url
    }

    private func get<Response: Decodable>(_ path: String, _ query: [String: String]) async throws -> Response {
        let data = try await send(makeURL(path, query))
        do {
            return try JSONDecoder.soundCloud.decode(Response.self, from: data)
        } catch {
            throw MusicSourceError.invalidResponse
        }
    }

    private func send(_ url: URL, isRetry: Bool = false) async throws -> Data {
        let token = try await auth.validAccessToken(forceRefresh: isRetry)
        var request = URLRequest(url: url)
        request.setValue("OAuth \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw MusicSourceError.invalidResponse }
        if http.statusCode == 401 && !isRetry {
            return try await send(url, isRetry: true)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw MusicSourceError.server(http.statusCode)
        }
        return data
    }
}

private final class StopRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
