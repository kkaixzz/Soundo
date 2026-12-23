import Foundation

/// Where a track comes from. `preview` entries are placeholders with no audio.
enum TrackSource: String, Codable, Hashable {
    case local
    case soundcloud
    case preview
}

/// One track, from any music source. It carries everything a real SoundCloud
/// track needs (id, title, artist, artwork URL, duration, permalink URL).
struct TrackModel: Identifiable, Hashable, Codable {
    let id: String
    let source: TrackSource
    var title: String
    var artist: String
    /// Account that uploaded the track (SoundCloud attribution).
    var uploader: String?
    var artworkURL: URL?
    /// Length in seconds. Zero when unknown.
    var duration: TimeInterval
    var permalinkURL: URL?
    /// Fallback artwork when there is no image.
    var symbol: String
    var color: String

    init(
        id: String,
        source: TrackSource,
        title: String,
        artist: String,
        uploader: String? = nil,
        artworkURL: URL? = nil,
        duration: TimeInterval = 0,
        permalinkURL: URL? = nil,
        symbol: String = "waveform",
        color: String? = nil
    ) {
        self.id = id
        self.source = source
        self.title = title
        self.artist = artist
        self.uploader = uploader
        self.artworkURL = artworkURL
        self.duration = duration
        self.permalinkURL = permalinkURL
        self.symbol = symbol
        self.color = color ?? TrackModel.color(for: id)
    }

    var isPlayable: Bool { source != .preview }

    var durationText: String { TrackModel.timeText(duration) }

    static func timeText(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    /// A stable placeholder colour derived from the id.
    static func color(for id: String) -> String {
        let palette = ["purple", "orange", "blue", "pink"]
        let sum = id.unicodeScalars.reduce(0) { ($0 &+ Int($1.value)) % 10_000 }
        return palette[sum % palette.count]
    }

    /// Placeholders shown only while the library is empty. They never play.
    static let previews: [TrackModel] = [
        TrackModel(id: "demo-1", source: .preview, title: "Midnight Drive", artist: "Soundo Preview", duration: 222, symbol: "moon.stars.fill", color: "purple"),
        TrackModel(id: "demo-2", source: .preview, title: "No Signal", artist: "Soundo Preview", duration: 178, symbol: "waveform", color: "orange"),
        TrackModel(id: "demo-3", source: .preview, title: "After Hours", artist: "Soundo Preview", duration: 256, symbol: "sparkles", color: "blue"),
        TrackModel(id: "demo-4", source: .preview, title: "Slow Motion", artist: "Soundo Preview", duration: 211, symbol: "cloud.fill", color: "pink")
    ]
}
