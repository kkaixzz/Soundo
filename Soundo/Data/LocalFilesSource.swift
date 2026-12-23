import AVFoundation
import Foundation

/// What is stored on disk for one imported file. Only file names are saved,
/// because the app's folder path changes between installs.
struct LocalTrackRecord: Codable, Identifiable {
    let id: String
    var fileName: String
    var title: String
    var artist: String
    var duration: TimeInterval
    var artworkFileName: String?
    var dateAdded: Date
    var liked: Bool
}

/// Audio files the user imported, copied into the app's Documents folder.
@MainActor
final class LocalFilesSource: ObservableObject, MusicSource {
    @Published private(set) var records: [LocalTrackRecord] = []
    @Published private(set) var isImporting = false

    let sourceID = TrackSource.local
    let displayName = "On this iPhone"
    let isAvailable = true
    let capabilities: SourceCapabilities = [.search, .trackDetail, .library]

    private let folder: URL
    private var indexURL: URL { folder.appendingPathComponent("index.json") }

    init(folder: URL? = nil) {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.folder = folder ?? documents.appendingPathComponent("Imported", isDirectory: true)
        try? FileManager.default.createDirectory(at: self.folder, withIntermediateDirectories: true)
        load()
    }

    /// Newest first.
    var tracks: [TrackModel] {
        records.sorted { $0.dateAdded > $1.dateAdded }.map { model(for: $0) }
    }

    var likedTracks: [TrackModel] {
        records.filter(\.liked).sorted { $0.dateAdded > $1.dateAdded }.map { model(for: $0) }
    }

    func isLiked(_ id: String) -> Bool {
        records.first { $0.id == id }?.liked ?? false
    }

    func toggleLike(_ id: String) {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        records[index].liked.toggle()
        save()
    }

    /// Copies the picked files in. Returns one message per file that failed.
    func importFiles(_ urls: [URL]) async -> [String] {
        isImporting = true
        defer { isImporting = false }
        var failures: [String] = []
        for url in urls {
            do {
                try await importFile(url)
            } catch {
                failures.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
        return failures
    }

    func delete(_ id: String) {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        let record = records.remove(at: index)
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(record.fileName))
        if let artwork = record.artworkFileName {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(artwork))
        }
        save()
    }

    // MARK: - MusicSource

    func searchTracks(_ query: String) async throws -> [TrackModel] {
        matches(query)
    }

    func matches(_ query: String) -> [TrackModel] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        return tracks.filter {
            $0.title.localizedCaseInsensitiveContains(needle)
                || $0.artist.localizedCaseInsensitiveContains(needle)
        }
    }

    func trackDetail(id: String) async throws -> TrackModel {
        guard let record = records.first(where: { $0.id == id }) else {
            throw MusicSourceError.fileMissing
        }
        return model(for: record)
    }

    func streamURL(for track: TrackModel) async throws -> URL {
        guard let record = records.first(where: { $0.id == track.id }) else {
            throw MusicSourceError.fileMissing
        }
        let url = folder.appendingPathComponent(record.fileName)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw MusicSourceError.fileMissing
        }
        return url
    }

    func librarySection(_ section: LibrarySection) async throws -> LibraryContent {
        switch section {
        case .liked: return .tracks(likedTracks)
        case .uploads: return .tracks([])
        case .playlists: return .playlists([])
        case .following: return .artists([])
        }
    }

    // MARK: - Storage

    private func model(for record: LocalTrackRecord) -> TrackModel {
        TrackModel(
            id: record.id,
            source: .local,
            title: record.title,
            artist: record.artist,
            artworkURL: record.artworkFileName.map { folder.appendingPathComponent($0) },
            duration: record.duration
        )
    }

    private func importFile(_ source: URL) async throws {
        let id = UUID().uuidString
        let ext = source.pathExtension.isEmpty ? "m4a" : source.pathExtension.lowercased()
        let fileName = "\(id).\(ext)"
        let destination = folder.appendingPathComponent(fileName)

        try await Task.detached(priority: .userInitiated) {
            try LocalFilesSource.copy(source, to: destination)
        }.value

        do {
            let asset = AVURLAsset(url: destination)
            guard try await asset.load(.isPlayable) else {
                throw MusicSourceError.unavailable("iOS can't play this file format.")
            }
            let duration = try await asset.load(.duration).seconds
            let metadata = (try? await asset.load(.commonMetadata)) ?? []

            var title: String?
            var artist: String?
            var artworkData: Data?
            for item in metadata {
                switch item.commonKey {
                case .commonKeyTitle?:
                    title = try? await item.load(.stringValue)
                case .commonKeyArtist?:
                    artist = try? await item.load(.stringValue)
                case .commonKeyArtwork?:
                    artworkData = try? await item.load(.dataValue)
                default:
                    break
                }
            }

            var artworkFileName: String?
            if let artworkData {
                let name = "\(id).artwork"
                if (try? artworkData.write(to: folder.appendingPathComponent(name))) != nil {
                    artworkFileName = name
                }
            }

            let fallback = LocalFilesSource.names(fromFileName: source.deletingPathExtension().lastPathComponent)
            records.append(LocalTrackRecord(
                id: id,
                fileName: fileName,
                title: title?.nonBlank ?? fallback.title,
                artist: artist?.nonBlank ?? fallback.artist,
                duration: duration.isFinite ? duration : 0,
                artworkFileName: artworkFileName,
                dateAdded: Date(),
                liked: false
            ))
            save()
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }

    private nonisolated static func copy(_ source: URL, to destination: URL) throws {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }

        var coordinationError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordinationError) { readable in
            do {
                try FileManager.default.copyItem(at: readable, to: destination)
            } catch {
                copyError = error
            }
        }
        if let error = coordinationError ?? copyError { throw error }
    }

    /// "Artist - Title" file names are split; anything else is the title.
    nonisolated static func names(fromFileName name: String) -> (title: String, artist: String) {
        let parts = name.components(separatedBy: " - ")
        if parts.count >= 2, let artist = parts[0].nonBlank,
           let title = parts.dropFirst().joined(separator: " - ").nonBlank {
            return (title, artist)
        }
        return (name, "Unknown artist")
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL) else { return }
        do {
            let saved = try JSONDecoder().decode([LocalTrackRecord].self, from: data)
            records = saved.filter {
                FileManager.default.fileExists(atPath: folder.appendingPathComponent($0.fileName).path)
            }
        } catch {
            // Keep the unreadable index aside instead of overwriting it.
            let backup = folder.appendingPathComponent("index.unreadable.json")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.moveItem(at: indexURL, to: backup)
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(records) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }
}

extension String {
    /// The trimmed string, or nil when nothing is left.
    var nonBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
