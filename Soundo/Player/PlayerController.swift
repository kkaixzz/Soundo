import AVFoundation
import Combine
import MediaPlayer
import UIKit

/// Elapsed time lives in its own object so that only the views showing the
/// scrubber redraw twice a second.
@MainActor
final class PlaybackProgress: ObservableObject {
    @Published var elapsed: TimeInterval = 0
    @Published var duration: TimeInterval = 0
}

/// The one audio player in the app: AVPlayer, queue, background audio,
/// lock-screen controls, interruptions and route changes.
@MainActor
final class PlayerController: ObservableObject {
    typealias StreamResolver = (TrackModel) async throws -> URL

    @Published private(set) var queue = PlaybackQueue()
    /// True when playback is wanted (it may still be buffering).
    @Published private(set) var isPlaying = false
    @Published private(set) var isBuffering = false
    @Published var errorMessage: String?
    @Published private(set) var recentlyPlayed: [TrackModel] = []

    let progress = PlaybackProgress()

    var current: TrackModel? { queue.current?.track }
    var repeatMode: RepeatMode { queue.repeatMode }
    var isShuffled: Bool { queue.isShuffled }

    private static let recentKey = "soundo.recentLocalTrackIDs"
    private static let recentLimit = 20

    private var player = AVPlayer()
    private let resolveStream: StreamResolver
    private var loadTask: Task<Void, Never>?
    private var resolvingEntryID: UUID?
    private var loadedEntryID: UUID?
    private var itemStatusObservation: NSKeyValueObservation?
    private var timeObserver: Any?
    /// Observers tied to the current AVPlayer object.
    private var playerSubscriptions = Set<AnyCancellable>()
    private var cancellables = Set<AnyCancellable>()
    private var resumeAfterInterruption = false
    private var pendingSeeks = 0
    private var artwork: (trackID: String, item: MPMediaItemArtwork)?

    init(resolveStream: @escaping StreamResolver) {
        self.resolveStream = resolveStream
        configureAudioSession()
        observePlayer()
        observeSystem()
        configureRemoteCommands()
    }

    // MARK: - Transport

    /// Replaces the queue with `tracks` and starts at `index`.
    func play(_ tracks: [TrackModel], startingAt index: Int) {
        guard tracks.indices.contains(index), tracks[index].isPlayable else { return }
        let chosen = tracks[index]
        let playable = tracks.filter { $0.isPlayable }
        let start = playable.firstIndex { $0.id == chosen.id } ?? 0
        queue.load(playable, startAt: start)
        loadCurrent(autoplay: true)
    }

    func play() {
        guard let entry = queue.current else { return }
        if resolvingEntryID == entry.id {
            isPlaying = true
            return
        }
        if loadedEntryID != entry.id {
            loadCurrent(autoplay: true)
            return
        }
        guard activateSession() else { return }
        errorMessage = nil
        isPlaying = true
        if progress.duration > 0 && progress.elapsed >= progress.duration - 0.25 {
            seek(to: 0)
        }
        player.play()
        updateNowPlayingInfo()
    }

    func pause() {
        // A pause the listener asked for must not be undone when an
        // interruption ends.
        resumeAfterInterruption = false
        isPlaying = false
        isBuffering = resolvingEntryID != nil
        player.pause()
        updateNowPlayingInfo()
    }

    func togglePlayPause() {
        if isPlaying { pause() } else { play() }
    }

    func next() {
        guard !queue.isEmpty else { return }
        if queue.advance(automatic: false) != nil {
            loadCurrent(autoplay: isPlaying)
        } else {
            pause()
            seek(to: 0)
        }
    }

    /// Restarts the track after three seconds, otherwise goes back one.
    func previous() {
        guard let before = queue.current else { return }
        if progress.elapsed > 3 {
            seek(to: 0)
            return
        }
        queue.goBack()
        if queue.current?.id == before.id {
            seek(to: 0)
        } else {
            loadCurrent(autoplay: isPlaying)
        }
    }

    func seek(to seconds: TimeInterval) {
        guard loadedEntryID != nil, seconds.isFinite else { return }
        let upper = progress.duration > 0 ? progress.duration : seconds
        let target = min(max(seconds, 0), upper)
        progress.elapsed = target
        pendingSeeks += 1
        let time = CMTime(seconds: target, preferredTimescale: 600)
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.pendingSeeks = max(0, self.pendingSeeks - 1)
                self.updateNowPlayingInfo()
            }
        }
    }

    // MARK: - Queue

    func toggleShuffle() {
        queue.setShuffled(!queue.isShuffled)
        updateNowPlayingInfo()
    }

    func cycleRepeat() {
        queue.repeatMode = queue.repeatMode.next
        updateNowPlayingInfo()
    }

    func jump(to entryID: UUID) {
        if queue.jump(to: entryID) != nil {
            loadCurrent(autoplay: true)
        }
    }

    func playNext(_ track: TrackModel) {
        guard track.isPlayable else { return }
        if queue.isEmpty {
            play([track], startingAt: 0)
        } else {
            queue.insertNext(track)
            updateNowPlayingInfo()
        }
    }

    func addToQueue(_ track: TrackModel) {
        guard track.isPlayable else { return }
        if queue.isEmpty {
            play([track], startingAt: 0)
        } else {
            queue.append(track)
            updateNowPlayingInfo()
        }
    }

    /// Drops a track that no longer exists (a deleted file).
    func remove(trackID: String) {
        recentlyPlayed.removeAll { $0.id == trackID }
        saveRecent()
        guard queue.playOrder.contains(where: { $0.track.id == trackID }) else { return }
        let hasFollower = queue.upNext.contains { $0.track.id != trackID }
        guard queue.remove(trackID: trackID) else {
            updateNowPlayingInfo()
            return
        }
        if queue.isEmpty {
            stop()
        } else if hasFollower {
            loadCurrent(autoplay: isPlaying)
        } else if queue.repeatMode == .all {
            queue.jump(to: queue.playOrder[0].id)
            loadCurrent(autoplay: isPlaying)
        } else {
            // It was the last one: don't start an earlier track unasked.
            loadCurrent(autoplay: false)
        }
    }

    /// Only local history is saved. Streamed content is kept for the session.
    func restoreRecent(from library: [TrackModel]) {
        let ids = UserDefaults.standard.stringArray(forKey: Self.recentKey) ?? []
        recentlyPlayed = ids.compactMap { id in library.first { $0.id == id } }
    }

    // MARK: - Loading

    private func loadCurrent(autoplay: Bool) {
        guard let entry = queue.current else {
            stop()
            return
        }
        loadTask?.cancel()
        errorMessage = nil
        unloadItem()
        resolvingEntryID = entry.id
        isPlaying = autoplay
        isBuffering = true
        progress.elapsed = 0
        progress.duration = entry.track.duration
        updateNowPlayingInfo()
        loadArtwork(for: entry.track)

        let resolve = resolveStream
        loadTask = Task { [weak self] in
            do {
                let url = try await resolve(entry.track)
                try Task.checkCancellation()
                self?.attach(url, for: entry)
            } catch {
                if Task.isCancelled { return }
                self?.fail(error.localizedDescription, entryID: entry.id)
            }
        }
    }

    private func attach(_ url: URL, for entry: QueueEntry) {
        guard queue.current?.id == entry.id else { return }
        resolvingEntryID = nil
        let item = AVPlayerItem(url: url)
        let entryID = entry.id
        itemStatusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] observed, _ in
            let status = observed.status
            let message = observed.error?.localizedDescription
            let seconds = observed.duration.seconds
            Task { @MainActor in
                self?.itemStatusChanged(status, message: message, duration: seconds, entryID: entryID)
            }
        }
        loadedEntryID = entry.id
        player.replaceCurrentItem(with: item)
        if isPlaying {
            if activateSession() {
                player.play()
            } else {
                isPlaying = false
            }
        }
        remember(entry.track)
        updateNowPlayingInfo()
    }

    private func itemStatusChanged(_ status: AVPlayerItem.Status, message: String?,
                                   duration: Double, entryID: UUID) {
        guard loadedEntryID == entryID else { return }
        switch status {
        case .readyToPlay:
            if duration.isFinite, duration > 0 {
                progress.duration = duration
            }
            if !isPlaying { isBuffering = false }
            updateNowPlayingInfo()
        case .failed:
            fail(message ?? "This track could not be played.", entryID: entryID)
        default:
            break
        }
    }

    private func fail(_ message: String, entryID: UUID) {
        guard queue.current?.id == entryID else { return }
        unloadItem()
        isPlaying = false
        isBuffering = false
        errorMessage = message
        updateNowPlayingInfo()
    }

    private func unloadItem() {
        player.pause()
        itemStatusObservation = nil
        player.replaceCurrentItem(with: nil)
        loadedEntryID = nil
        resolvingEntryID = nil
        pendingSeeks = 0
    }

    private func stop() {
        loadTask?.cancel()
        unloadItem()
        queue.load([], startAt: 0)
        isPlaying = false
        isBuffering = false
        progress.elapsed = 0
        progress.duration = 0
        artwork = nil
        updateNowPlayingInfo()
    }

    private func itemEnded() {
        if queue.repeatMode == .one {
            seek(to: 0)
            player.play()
            return
        }
        if queue.advance(automatic: true) != nil {
            loadCurrent(autoplay: true)
        } else {
            pause()
            seek(to: 0)
        }
    }

    private func remember(_ track: TrackModel) {
        recentlyPlayed.removeAll { $0.id == track.id }
        recentlyPlayed.insert(track, at: 0)
        if recentlyPlayed.count > Self.recentLimit {
            recentlyPlayed.removeLast(recentlyPlayed.count - Self.recentLimit)
        }
        saveRecent()
    }

    private func saveRecent() {
        let ids = recentlyPlayed.filter { $0.source == .local }.map(\.id)
        UserDefaults.standard.set(ids, forKey: Self.recentKey)
    }

    // MARK: - Observers

    private func observePlayer() {
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            let seconds = time.seconds
            Task { @MainActor in
                guard let self, self.pendingSeeks == 0, self.loadedEntryID != nil,
                      seconds.isFinite else { return }
                self.progress.elapsed = max(0, seconds)
            }
        }

        player.publisher(for: \.timeControlStatus)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                guard let self else { return }
                switch status {
                case .playing:
                    self.isBuffering = false
                    self.updateNowPlayingInfo()
                case .waitingToPlayAtSpecifiedRate:
                    self.isBuffering = self.isPlaying
                default:
                    if self.resolvingEntryID == nil { self.isBuffering = false }
                }
            }
            .store(in: &playerSubscriptions)

        NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                guard let self, let item = note.object as? AVPlayerItem,
                      item === self.player.currentItem else { return }
                self.itemEnded()
            }
            .store(in: &playerSubscriptions)
    }

    private func observeSystem() {
        let center = NotificationCenter.default

        center.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in self?.handleInterruption(note) }
            .store(in: &cancellables)

        center.publisher(for: AVAudioSession.routeChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in self?.handleRouteChange(note) }
            .store(in: &cancellables)

        center.publisher(for: AVAudioSession.mediaServicesWereResetNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.rebuildPlayer() }
            .store(in: &cancellables)
    }

    /// The media server restarted: the old player object can't be used again.
    private func rebuildPlayer() {
        loadTask?.cancel()
        unloadItem()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        playerSubscriptions.removeAll()
        player = AVPlayer()
        observePlayer()
        configureAudioSession()
        resumeAfterInterruption = false
        isPlaying = false
        isBuffering = false
        progress.elapsed = 0
        updateNowPlayingInfo()
    }

    private func handleInterruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            let wasPlaying = isPlaying || resumeAfterInterruption
            pause()
            resumeAfterInterruption = wasPlaying
        case .ended:
            let rawOptions = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
            if resumeAfterInterruption && options.contains(.shouldResume) { play() }
            resumeAfterInterruption = false
        @unknown default:
            break
        }
    }

    /// Pause when headphones are unplugged or Bluetooth disconnects.
    private func handleRouteChange(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        if reason == .oldDeviceUnavailable && isPlaying {
            pause()
        }
    }

    // MARK: - Audio session

    private func configureAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        } catch {
            errorMessage = "Audio setup failed: \(error.localizedDescription)"
        }
    }

    private func activateSession() -> Bool {
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            return true
        } catch {
            errorMessage = "Audio is unavailable right now."
            return false
        }
    }

    // MARK: - Lock screen and Control Center

    private func configureRemoteCommands() {
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.addTarget { [weak self] _ in
            self?.play()
            return .success
        }
        commands.pauseCommand.addTarget { [weak self] _ in
            self?.pause()
            return .success
        }
        commands.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.togglePlayPause()
            return .success
        }
        commands.nextTrackCommand.addTarget { [weak self] _ in
            self?.next()
            return .success
        }
        commands.previousTrackCommand.addTarget { [weak self] _ in
            self?.previous()
            return .success
        }
        commands.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seek(to: event.positionTime)
            return .success
        }
        commands.skipForwardCommand.isEnabled = false
        commands.skipBackwardCommand.isEnabled = false
    }

    private func updateNowPlayingInfo() {
        let center = MPNowPlayingInfoCenter.default()
        let commands = MPRemoteCommandCenter.shared()
        commands.nextTrackCommand.isEnabled = queue.hasNext
        commands.previousTrackCommand.isEnabled = !queue.isEmpty

        guard let track = current else {
            center.nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyPlaybackDuration: progress.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: progress.elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: queue.position,
            MPNowPlayingInfoPropertyPlaybackQueueCount: queue.playOrder.count
        ]
        if let artwork, artwork.trackID == track.id {
            info[MPMediaItemPropertyArtwork] = artwork.item
        }
        center.nowPlayingInfo = info
    }

    private func loadArtwork(for track: TrackModel) {
        guard artwork?.trackID != track.id else { return }
        artwork = nil
        guard let url = track.artworkURL else { return }
        Task { [weak self] in
            let data: Data?
            if url.isFileURL {
                data = try? Data(contentsOf: url)
            } else {
                data = try? await URLSession.shared.data(from: url).0
            }
            guard let data, let image = UIImage(data: data),
                  let self, self.current?.id == track.id else { return }
            self.artwork = (track.id, PlayerController.makeArtwork(image))
            self.updateNowPlayingInfo()
        }
    }

    /// The system calls the image handler off the main thread.
    private nonisolated static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
