import SafariServices
import StoreKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(Library.self) private var library
    @Environment(Cloud.self) private var cloud
    @Environment(\.dismiss) private var dismiss
    @State private var connecting = false
    @State private var page: Page?

    private struct Page: Identifiable { let url: URL; var id: URL { url } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if library.shared.unlimited {
                        Label("Unlimited snippets", systemImage: "checkmark.seal.fill").foregroundStyle(.tint)
                    } else {
                        NavigationLink { PaywallView(reachedLimit: false) } label: { Label("Unlimited snippets", systemImage: "infinity") }
                    }
                    NavigationLink { SetupView() } label: { Label("Turn on the keyboard", systemImage: "keyboard") }
                    NavigationLink { SafariView() } label: { Label("Keywords in Safari", systemImage: "safari") }.accessibilityIdentifier("safari")
                }
                Section {
                    if cloud.isConnected {
                        Label("Your library is connected", systemImage: "checkmark.circle.fill").foregroundStyle(.tint)
                        Button("Read it again", systemImage: "arrow.clockwise") { Task { await cloud.read() } }.disabled(cloud.isReading)
                        Button("Your account, and how to delete it", systemImage: "person.crop.circle") { page = Page(url: Links.account) }
                        Button("Disconnect this iPhone", systemImage: "xmark.circle", role: .destructive) { cloud.disconnect() }
                    } else {
                        Button("Connect your Slashtype library", systemImage: "laptopcomputer.and.iphone") { connecting = true }.accessibilityIdentifier("connect")
                    }
                } header: { Text("Slashtype on your Mac") } footer: {
                    Text(cloud.isConnected ? "New snippets you add here go to your library, so your Macs type them too." : "Do you type with Slashtype on a Mac? Connect it, and the same snippets are on this keyboard. Without it, everything stays on this iPhone.")
                }
                Section {
                    Link(destination: Links.help) { Label("Ask us something", systemImage: "envelope") }
                    Button("Privacy", systemImage: "hand.raised") { page = Page(url: Links.privacy) }
                    Button("Terms of use", systemImage: "doc.text") { page = Page(url: Links.terms) }
                } footer: { Text(verbatim: "Slashtype \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")") }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: LibraryView.Place.self) { _ in PracticeView() }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $connecting) { ConnectView() }
            .sheet(item: $page) { Browser(url: $0.url).ignoresSafeArea() }
        }
    }
}

/// The code this phone shows and slashtype.co asks the person for. The page opens over it, so the button copies it first.
struct ConnectView: View {
    @Environment(Cloud.self) private var cloud
    @Environment(\.dismiss) private var dismiss
    @State private var pairing: Cloud.Pairing?
    @State private var failed = false
    @State private var browsing = false
    @State private var attempt = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Spacer()
                if let pairing {
                    Text("Your code").font(.headline).foregroundStyle(.secondary)
                    Text(pairing.code).font(.system(.largeTitle, design: .monospaced).weight(.bold)).textSelection(.enabled)
                    Text("The button copies this code. Sign in on slashtype.co and paste it there. Then your snippets appear here.").multilineTextAlignment(.center).foregroundStyle(.secondary)
                    Button { copy(pairing.code); browsing = true } label: { Text("Continue on slashtype.co").fontWeight(.semibold).frame(maxWidth: .infinity).padding(.vertical, 6) }
                        .buttonStyle(.borderedProminent).controlSize(.large).accessibilityIdentifier("copy-and-continue")
                } else if failed {
                    ContentUnavailableView { Label("Not connected", systemImage: "wifi.slash") } description: { Text("Check your internet connection and try again.") } actions: { Button("Try again") { failed = false; attempt += 1 } }
                } else { ProgressView() }
                Spacer()
            }
            .padding(26)
            .navigationTitle("Connect your library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .sheet(isPresented: $browsing) { if let pairing { Browser(url: pairing.url).ignoresSafeArea() } }
            .task(id: attempt) {
                guard let new = try? await cloud.startPairing() else { failed = true; return }
                pairing = new
                if await cloud.finish(new) { browsing = false; dismiss() } else if !Task.isCancelled { pairing = nil; browsing = false; failed = true }
            }
        }
    }
}

/// On this device alone, and no longer than the code works (20 minutes).
private func copy(_ code: String) {
    UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: code]], options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(20 * 60)])
}

struct Browser: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

/// The one purchase: no limit, paid once.
struct PaywallView: View {
    let reachedLimit: Bool
    /// Opened for a purchase begun on the App Store page: Apple's question follows at once.
    var fromTheStore = false
    @Environment(Library.self) private var library
    @Environment(Shop.self) private var shop
    @Environment(\.purchase) private var purchase
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                Image(systemName: "infinity").font(.system(size: 44, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 92, height: 92).background(.tint, in: .rect(cornerRadius: 22)).padding(.top, 36).accessibilityHidden(true)
                Text("Unlimited snippets").font(.largeTitle.bold())
                Text(reachedLimit ? "Your \(SharedLibrary.freeLimit) free snippets are in use. Keep adding, without a limit." : "The first \(SharedLibrary.freeLimit) are free. Keep adding, without a limit.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 14) {
                    line("As many snippets as you want")
                    line("Pay once. No subscription, nothing renews")
                    line("On all your iPhones and iPads, and for your family")
                }
                .padding(.vertical, 8)
                if library.shared.unlimited {
                    Label("Yours. Thank you!", systemImage: "checkmark.seal.fill").font(.headline).foregroundStyle(.tint)
                } else {
                    Button { Task { await buy() } } label: {
                        Group { if busy { ProgressView() } else if let price = shop.unlimited?.displayPrice { Text("Unlock for \(price)") } else { Text("Unlock") } }
                            .fontWeight(.semibold).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(busy).accessibilityIdentifier("buy")
                    Button("Restore purchase") { Task { busy = true; if await !shop.restore() { message = String(localized: "We found no purchase on this Apple account.") }; busy = false } }.disabled(busy)
                }
                if let message { Text(message).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                HStack(spacing: 18) { Link("Terms", destination: Links.terms); Link("Privacy", destination: Links.privacy) }.font(.footnote)
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .overlay(alignment: .topTrailing) {
            if reachedLimit || fromTheStore { Button("Close", systemImage: "xmark.circle.fill") { dismiss() }.labelStyle(.iconOnly).font(.title2).foregroundStyle(.secondary).padding(16) }
        }
        .task {
            await shop.load()
            guard fromTheStore, shop.asked else { return }
            shop.asked = false
            if !library.shared.unlimited { await buy() }
        }
    }

    private func line(_ text: LocalizedStringKey) -> some View {
        Label { Text(text) } icon: { Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(.tint) }
    }

    private func buy() async {
        busy = true
        defer { busy = false }
        switch await shop.buy(with: purchase) {
        case .bought: if reachedLimit { dismiss() }
        case .waiting: message = String(localized: "Your purchase waits for approval. It unlocks by itself.")
        case .cancelled: break
        case .failed: message = String(localized: "The purchase did not go through. Nothing was charged. Please try again.")
        }
    }
}
