import Foundation

struct Track: Identifiable, Hashable {
    let id: String
    let title: String
    let artist: String
    let duration: String
    let symbol: String
    let color: String

    static let previews: [Track] = [
        .init(id: "demo-1", title: "Midnight Drive", artist: "Soundo Preview", duration: "3:42", symbol: "moon.stars.fill", color: "purple"),
        .init(id: "demo-2", title: "No Signal", artist: "Soundo Preview", duration: "2:58", symbol: "waveform", color: "orange"),
        .init(id: "demo-3", title: "After Hours", artist: "Soundo Preview", duration: "4:16", symbol: "sparkles", color: "blue"),
        .init(id: "demo-4", title: "Slow Motion", artist: "Soundo Preview", duration: "3:31", symbol: "cloud.fill", color: "pink")
    ]
}
