import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var library: LocalFilesSource
    @EnvironmentObject private var auth: SoundCloudAuth
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Settings").font(.system(size: 24, weight: .bold))
                Spacer()
                Button("Done") { dismiss() }.font(.system(size: 14, weight: .bold))
            }
            .padding(20)

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    soundCloud
                    block(title: "Your files", detail: "\(library.records.count) imported. Delete one from its ••• menu.")
                    block(title: "About", detail: "Soundo \(version). Just the music.")
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(SoundoStyle.background.ignoresSafeArea())
    }

    private var soundCloud: some View {
        VStack(alignment: .leading, spacing: 10) {
            block(title: "SoundCloud", detail: status)
            if auth.isConnected {
                Button("Disconnect SoundCloud", role: .destructive) {
                    Task { await auth.disconnect() }
                }
                .font(.system(size: 13, weight: .bold))
            } else if auth.isConfigured {
                Button {
                    Task { await auth.connect() }
                } label: {
                    CapsuleLabel(title: "Connect SoundCloud", symbol: "link")
                }
                .disabled(auth.isWorking)
            }
            if let message = auth.errorMessage {
                Text(message).font(.system(size: 11)).foregroundStyle(.red)
            }
        }
    }

    private var status: String {
        if auth.isConnected { return "Connected." }
        if auth.isConfigured { return "SoundCloud isn't connected. Sign-in happens on SoundCloud's own page." }
        return "SoundCloud isn't connected. This build has no API credentials, so sign-in is turned off."
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    private func block(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title.uppercased()).font(.system(size: 10, weight: .bold)).tracking(2).foregroundStyle(SoundoStyle.orange)
            Text(detail).font(.system(size: 13)).foregroundStyle(.white.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
