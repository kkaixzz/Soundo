// Temporary test harness. Lives only on the test branch, never on main.
import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit

@MainActor
enum SelfTest {
    static var started = false
    static var failures = 0
    static var shots: [UIImage] = []

    static func check(_ ok: Bool, _ name: String, _ detail: String = "") {
        print("SELFTEST \(ok ? "PASS" : "FAIL") \(name) \(detail)")
        if !ok { failures += 1 }
        fflush(stdout)
    }

    static func wait(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    static func run(_ app: AppModel) async {
        guard !started else { return }
        started = true
        print("SELFTEST start")
        queueTests()
        pureTests(app)
        await wait(1)
        await shot(AnyView(RootView(app: app)), app)
        await playbackTests(app)
        await screenshots(app)
        print("SELFTEST done failures=\(failures)")
        fflush(stdout)
        exit(0)
    }

    static func queueTests() {
        let list = (1...4).map { TrackModel(id: "t\($0)", source: .local, title: "T\($0)", artist: "A") }
        var q = PlaybackQueue()
        q.load(list, startAt: 1)
        check(q.current?.track.id == "t2", "queue.load")
        check(q.advance(automatic: false)?.track.id == "t3", "queue.next")
        check(q.goBack()?.track.id == "t2", "queue.previous")
        q.load(list, startAt: 3)
        check(q.advance(automatic: true) == nil && q.current?.track.id == "t4", "queue.endWithRepeatOff")
        q.repeatMode = .all
        check(q.advance(automatic: true)?.track.id == "t1", "queue.repeatAllWraps")
        check(q.goBack()?.track.id == "t4", "queue.repeatAllBackWraps")
        q.repeatMode = .one
        check(q.advance(automatic: true)?.track.id == "t4", "queue.repeatOneReplays")
        q.load(list, startAt: 2)
        check(q.advance(automatic: false)?.track.id == "t4", "queue.repeatOneManualNext")
        q.repeatMode = .off
        q.load(list, startAt: 2)
        q.setShuffled(true)
        check(q.current?.track.id == "t3" && q.position == 0 && Set(q.playOrder.map(\.track.id)) == ["t1", "t2", "t3", "t4"], "queue.shuffleKeepsCurrent")
        q.setShuffled(false)
        check(q.current?.track.id == "t3" && q.playOrder.map(\.track.id) == ["t1", "t2", "t3", "t4"], "queue.unshuffle")
        q.insertNext(TrackModel(id: "x", source: .local, title: "X", artist: "A"))
        check(q.upNext.map(\.track.id) == ["x", "t4"], "queue.playNext")
        q.append(TrackModel(id: "y", source: .local, title: "Y", artist: "A"))
        check(q.upNext.map(\.track.id) == ["x", "t4", "y"], "queue.append")
        check(q.remove(trackID: "t1") == false && q.current?.track.id == "t3", "queue.removeEarlier")
        check(q.remove(trackID: "t3") == true && q.current?.track.id == "x", "queue.removeCurrent")
    }

    static func pureTests(_ app: AppModel) {
        check(PKCE.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1r1wW1gFWFOEjXk") == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM", "pkce.rfc7636Vector")
        let url = SoundCloudOAuth.authorizationURL(clientID: "abc", challenge: "ch", state: "st").absoluteString
        check(url.hasPrefix("https://secure.soundcloud.com/authorize?") && url.contains("code_challenge_method=S256") && url.contains("redirect_uri=soundo"), "oauth.authorizeURL", url)
        let good = URL(string: "soundo://oauth/callback?code=123&state=st")!
        check(SoundCloudOAuth.code(fromCallback: good, expectedState: "st") == "123", "oauth.callback")
        check(SoundCloudOAuth.code(fromCallback: good, expectedState: "other") == nil, "oauth.wrongState")

        let json = #"{"collection":[{"urn":"soundcloud:tracks:1","title":"One","duration":61000,"artwork_url":"https://i1.sndcdn.com/a.jpg","permalink_url":"https://soundcloud.com/u/one","access":"playable","user":{"username":"Up"}},{"urn":"soundcloud:tracks:2","title":"Two","access":"blocked"}],"next_href":null}"#
        let page = try? JSONDecoder.soundCloud.decode(SCPage<SCTrack>.self, from: Data(json.utf8))
        let models = page?.collection.compactMap(\.model) ?? []
        check(models.count == 1 && models.first?.duration == 61 && models.first?.uploader == "Up" && models.first?.permalinkURL != nil && models.first?.artworkURL != nil, "soundcloud.decodeTracks")
        let streams = #"{"hls_aac_160_url":"https://a","hls_mp3_128_url":"https://b","preview_mp3_128_url":"https://c"}"#
        check((try? JSONDecoder().decode(SCStreams.self, from: Data(streams.utf8)))?.best == "https://a", "soundcloud.decodeStreams")

        check(!app.auth.isConfigured && !app.auth.isConnected, "soundcloud.inactiveWithoutCredentials")
        check(app.onlineSearchSources.isEmpty, "soundcloud.notSearched")
        let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] ?? []
        check(modes.contains("audio"), "plist.backgroundAudio")
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        check((types.first?["CFBundleURLSchemes"] as? [String]) == ["soundo"], "plist.urlScheme")
        check((Bundle.main.object(forInfoDictionaryKey: "SoundCloudClientID") as? String) == "", "plist.emptyClientID")
    }

    /// A mono 16-bit sine wave as a WAV file.
    static func wav(_ name: String, seconds: Double, frequency: Double) -> URL {
        let rate = 22050
        let count = Int(seconds * Double(rate))
        var data = Data()
        func text(_ s: String) { data.append(contentsOf: Array(s.utf8)) }
        func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { data.append(contentsOf: $0) } }
        func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { data.append(contentsOf: $0) } }
        text("RIFF"); u32(36 + count * 2); text("WAVE")
        text("fmt "); u32(16); u16(1); u16(1); u32(rate); u32(rate * 2); u16(2); u16(16)
        text("data"); u32(count * 2)
        for i in 0..<count {
            let v = Int16(sin(2 * Double.pi * frequency * Double(i) / Double(rate)) * 3000)
            withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) }
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? data.write(to: url)
        return url
    }

    static func playbackTests(_ app: AppModel) async {
        let player = app.player
        let library = app.library
        let files = [
            wav("Tester - Tone A.wav", seconds: 8, frequency: 330),
            wav("Tester - Tone B.wav", seconds: 7, frequency: 440),
            wav("Tester - Tone C.wav", seconds: 6, frequency: 550)
        ]
        let failed = await library.importFiles(files)
        check(failed.isEmpty && library.records.count == 3, "import.threeFiles", "\(failed)")
        let tracks = library.tracks.sorted { $0.title < $1.title }
        guard tracks.count == 3 else { return }
        check(tracks[0].title == "Tone A" && tracks[0].artist == "Tester" && abs(tracks[0].duration - 8) < 0.2, "import.metadata", "\(tracks[0].title) / \(tracks[0].artist) / \(tracks[0].duration)")

        let junk = FileManager.default.temporaryDirectory.appendingPathComponent("broken.mp3")
        try? Data("not audio".utf8).write(to: junk)
        let bad = await library.importFiles([junk])
        check(bad.count == 1 && library.records.count == 3, "import.rejectsBrokenFile", "\(bad)")

        player.play(tracks, startingAt: 0)
        await wait(3)
        check(player.current?.title == "Tone A" && player.isPlaying && player.errorMessage == nil, "play.starts", player.errorMessage ?? "")
        check(player.progress.elapsed > 1.0, "play.timeAdvances", "elapsed=\(player.progress.elapsed)")
        let info = MPNowPlayingInfoCenter.default().nowPlayingInfo
        check(info?[MPMediaItemPropertyTitle] as? String == "Tone A", "lockscreen.nowPlayingInfo")
        check(AVAudioSession.sharedInstance().category == .playback, "session.playbackCategory")

        player.pause()
        await wait(0.6)
        let held = player.progress.elapsed
        await wait(1)
        check(!player.isPlaying && abs(player.progress.elapsed - held) < 0.3, "pause.holds")
        player.seek(to: 4)
        await wait(1)
        check(abs(player.progress.elapsed - 4) < 0.4, "seek.whilePaused", "elapsed=\(player.progress.elapsed)")
        player.play()
        await wait(1.5)
        check(player.progress.elapsed > 4.6, "play.resumesFromSeek", "elapsed=\(player.progress.elapsed)")

        player.next()
        await wait(1.5)
        check(player.current?.title == "Tone B" && player.isPlaying && player.progress.elapsed < 3, "next", "elapsed=\(player.progress.elapsed)")
        player.previous()
        await wait(1.5)
        check(player.current?.title == "Tone A", "previous.goesBack")
        player.seek(to: 5)
        await wait(0.6)
        player.previous()
        await wait(0.8)
        check(player.current?.title == "Tone A" && player.progress.elapsed < 2.5, "previous.restartsAfter3s")

        player.seek(to: player.progress.duration - 0.8)
        await wait(3)
        check(player.current?.title == "Tone B" && player.isPlaying, "end.autoAdvances", player.current?.title ?? "")

        player.cycleRepeat()
        player.cycleRepeat()
        check(player.repeatMode == .one, "repeat.cycleToOne")
        player.seek(to: player.progress.duration - 0.8)
        await wait(3)
        check(player.current?.title == "Tone B" && player.isPlaying && player.progress.elapsed < 3.5, "repeat.one", "elapsed=\(player.progress.elapsed)")

        player.cycleRepeat()
        player.cycleRepeat()
        check(player.repeatMode == .all, "repeat.cycleToAll")
        player.jump(to: player.queue.playOrder[2].id)
        await wait(1.5)
        player.seek(to: player.progress.duration - 0.8)
        await wait(3)
        check(player.current?.title == "Tone A" && player.isPlaying, "repeat.all", player.current?.title ?? "")

        player.cycleRepeat()
        player.cycleRepeat()
        check(player.repeatMode == .off, "repeat.cycleToOff")
        player.jump(to: player.queue.playOrder[2].id)
        await wait(1.5)
        player.seek(to: player.progress.duration - 0.8)
        await wait(3)
        check(player.current?.title == "Tone C" && !player.isPlaying && player.progress.elapsed < 0.5, "end.stopsAtEndOfQueue", "elapsed=\(player.progress.elapsed)")
        player.play()
        await wait(1.5)
        check(player.isPlaying && player.progress.elapsed > 0.5, "end.playAgain")

        player.toggleShuffle()
        check(player.isShuffled && player.current?.title == "Tone C" && player.queue.upNext.count == 2, "shuffle.on")
        player.toggleShuffle()
        check(!player.isShuffled && player.queue.position == 2, "shuffle.off")

        player.jump(to: player.queue.playOrder[0].id)
        await wait(1.5)
        let session = AVAudioSession.sharedInstance()
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: session, userInfo: [
            AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue
        ])
        await wait(0.6)
        check(!player.isPlaying, "interruption.pauses")
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: session, userInfo: [
            AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.ended.rawValue,
            AVAudioSessionInterruptionOptionKey: AVAudioSession.InterruptionOptions.shouldResume.rawValue
        ])
        await wait(0.6)
        check(player.isPlaying, "interruption.resumes")
        NotificationCenter.default.post(name: AVAudioSession.routeChangeNotification, object: session, userInfo: [
            AVAudioSessionRouteChangeReasonKey: AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
        ])
        await wait(0.6)
        check(!player.isPlaying, "route.unplugPauses")

        library.toggleLike(tracks[0].id)
        check(library.likedTracks.map(\.title) == ["Tone A"], "like")
        check(library.matches("tone b").map(\.title) == ["Tone B"], "search.local")
        check(player.recentlyPlayed.count == 3, "recentlyPlayed", "\(player.recentlyPlayed.count)")
        let reloaded = LocalFilesSource()
        check(reloaded.records.count == 3 && reloaded.likedTracks.count == 1, "persistence.reload")

        player.play(tracks, startingAt: 2)
        await wait(1.2)
        app.deleteLocalTrack(tracks[2].id)
        await wait(1.2)
        check(library.records.count == 2 && player.current?.id != tracks[2].id && player.errorMessage == nil, "delete.currentTrack", player.current?.title ?? "none")

        player.play(library.tracks.sorted { $0.title < $1.title }, startingAt: 0)
        await wait(2.5)
    }

    static func host(_ view: AnyView, _ app: AppModel) -> UIViewController {
        let root = ZStack {
            SoundoStyle.background.ignoresSafeArea()
            view
        }
        .environmentObject(app)
        .environmentObject(app.player)
        .environmentObject(app.library)
        .environmentObject(app.auth)
        .preferredColorScheme(.dark)
        .tint(SoundoStyle.orange)
        return UIHostingController(rootView: root)
    }

    static func shot(_ view: AnyView, _ app: AppModel) async {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scenes.first?.windows.first else {
            check(false, "screenshot.window")
            return
        }
        window.overrideUserInterfaceStyle = .dark
        window.rootViewController = host(view, app)
        await wait(2)
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
        shots.append(renderer.image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) })
        check(true, "screenshot.\(shots.count)")
    }

    static func screenshots(_ app: AppModel) async {
        await shot(AnyView(RootView(app: app)), app)
        await shot(AnyView(NowPlayingView(progress: app.player.progress)), app)
        await shot(AnyView(SearchView(searchText: .constant("tone"))), app)
        await shot(AnyView(LibraryDetailView(route: .files, remote: app.soundCloud, open: { _ in }, back: {}, importFiles: {})), app)
        await shot(AnyView(SettingsView()), app)
        guard let first = shots.first else { return }
        let width: CGFloat = 393
        let height = width * first.size.height / first.size.width
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: width * 3 + 24, height: height * 2 + 12)
        let sheet = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for (index, image) in shots.enumerated() {
                let x = CGFloat(index % 3) * (width + 12)
                let y = CGFloat(index / 3) * (height + 12)
                image.draw(in: CGRect(x: x, y: y, width: width, height: height))
            }
        }
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? sheet.pngData()?.write(to: documents.appendingPathComponent("shots.png"))
    }
}
