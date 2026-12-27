import SafariServices
import SwiftUI

/// Turning on the part of the app that works in Safari itself (Safari/), and seeing here that it worked (from iOS 26.2).
/// iOS has a door to that setting for apps, but it opened an empty page on the simulated iPhone and the app's own page on
/// the iPad (27 Dec 2026), so the steps tell the way by hand.
struct SafariView: View {
    static let identifier = "co.slashtype.ios.safari"
    @Environment(\.scenePhase) private var phase
    @State private var on = false

    var body: some View {
        List {
            Section {
                if on {
                    Label("On in Safari", systemImage: "checkmark.circle.fill").foregroundStyle(.green).fontWeight(.semibold)
                } else {
                    step(1, "Open the Settings app and tap Apps, then Safari, Extensions and Slashtype.")
                    step(2, "Turn on Allow Extension, and allow it on all websites.")
                    step(3, "Come back here.")
                }
            } header: {
                Text("On web pages you keep the keyboard you have: type a keyword in a text field and its text is there.").textCase(nil).font(.body).foregroundStyle(.primary).padding(.bottom, 8)
            } footer: { Text("What you type on web pages stays on your iPhone.") }
        }
        .navigationTitle("Keywords in Safari")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: phase, initial: true) { _, now in if now == .active { look() } }
    }

    private func look() {
        guard #available(iOS 26.2, *) else { return }
        SFSafariExtensionManager.getStateOfExtension(withIdentifier: Self.identifier) { state, _ in
            let enabled = state?.isEnabled ?? false
            Task { @MainActor in on = enabled }
        }
    }

    private func step(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(verbatim: String(n)).font(.headline.monospacedDigit()).foregroundStyle(.tint).frame(width: 18)
            Text(text)
        }
    }
}
