import SwiftUI

@main
struct SoundoApp: App {
    @StateObject private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView(app: app)
        }
    }
}

/// Hands the shared objects to the whole view tree.
struct RootView: View {
    let app: AppModel

    var body: some View {
        ContentView()
            .environmentObject(app)
            .environmentObject(app.player)
            .environmentObject(app.library)
            .environmentObject(app.auth)
            .preferredColorScheme(.dark)
            .tint(SoundoStyle.orange)
    }
}
