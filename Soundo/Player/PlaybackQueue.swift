import Foundation

enum RepeatMode: String, Codable, CaseIterable {
    case off, all, one

    var next: RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }
}

/// A slot in the queue. The same track can be queued more than once.
struct QueueEntry: Identifiable, Hashable {
    let id: UUID
    let track: TrackModel

    init(track: TrackModel) {
        self.id = UUID()
        self.track = track
    }
}

/// Queue, shuffle and repeat rules. Pure logic with no audio code.
struct PlaybackQueue {
    private(set) var originalOrder: [QueueEntry] = []
    private(set) var playOrder: [QueueEntry] = []
    private(set) var position = 0
    private(set) var isShuffled = false
    var repeatMode: RepeatMode = .off

    var isEmpty: Bool { playOrder.isEmpty }

    var current: QueueEntry? {
        playOrder.indices.contains(position) ? playOrder[position] : nil
    }

    var upNext: [QueueEntry] {
        guard position + 1 < playOrder.count else { return [] }
        return Array(playOrder[(position + 1)...])
    }

    var hasNext: Bool {
        position + 1 < playOrder.count || (repeatMode == .all && !playOrder.isEmpty)
    }

    mutating func load(_ tracks: [TrackModel], startAt index: Int) {
        originalOrder = tracks.map { QueueEntry(track: $0) }
        guard !originalOrder.isEmpty else {
            playOrder = []
            position = 0
            return
        }
        let start = min(max(index, 0), originalOrder.count - 1)
        if isShuffled {
            playOrder = shuffledOrder(startingWith: originalOrder[start])
            position = 0
        } else {
            playOrder = originalOrder
            position = start
        }
    }

    mutating func setShuffled(_ on: Bool) {
        guard on != isShuffled else { return }
        isShuffled = on
        guard let playing = current else { return }
        if on {
            playOrder = shuffledOrder(startingWith: playing)
            position = 0
        } else {
            playOrder = originalOrder
            position = originalOrder.firstIndex { $0.id == playing.id } ?? 0
        }
    }

    /// Moves forward. `automatic` means the track finished by itself, which
    /// is the only case where repeat-one replays it. Returns nil at the end.
    @discardableResult
    mutating func advance(automatic: Bool) -> QueueEntry? {
        guard !playOrder.isEmpty else { return nil }
        if automatic && repeatMode == .one { return current }
        if position + 1 < playOrder.count {
            position += 1
            return current
        }
        if repeatMode == .all {
            position = 0
            return current
        }
        return nil
    }

    @discardableResult
    mutating func goBack() -> QueueEntry? {
        guard !playOrder.isEmpty else { return nil }
        if position > 0 {
            position -= 1
        } else if repeatMode == .all {
            position = playOrder.count - 1
        }
        return current
    }

    @discardableResult
    mutating func jump(to entryID: UUID) -> QueueEntry? {
        guard let index = playOrder.firstIndex(where: { $0.id == entryID }) else { return nil }
        position = index
        return current
    }

    mutating func insertNext(_ track: TrackModel) {
        let entry = QueueEntry(track: track)
        guard let playing = current,
              let originalIndex = originalOrder.firstIndex(where: { $0.id == playing.id }) else {
            originalOrder = [entry]
            playOrder = [entry]
            position = 0
            return
        }
        originalOrder.insert(entry, at: originalIndex + 1)
        playOrder.insert(entry, at: position + 1)
    }

    mutating func append(_ track: TrackModel) {
        let entry = QueueEntry(track: track)
        originalOrder.append(entry)
        playOrder.append(entry)
    }

    /// Removes every entry for a track. Returns true when the current entry
    /// was removed (the queue then points at the following one).
    @discardableResult
    mutating func remove(trackID: String) -> Bool {
        let removedCurrent = current?.track.id == trackID
        let removedBefore = playOrder.prefix(position).filter { $0.track.id == trackID }.count
        originalOrder.removeAll { $0.track.id == trackID }
        playOrder.removeAll { $0.track.id == trackID }
        position -= removedBefore
        if position >= playOrder.count { position = max(0, playOrder.count - 1) }
        return removedCurrent
    }

    private func shuffledOrder(startingWith first: QueueEntry) -> [QueueEntry] {
        [first] + originalOrder.filter { $0.id != first.id }.shuffled()
    }
}
