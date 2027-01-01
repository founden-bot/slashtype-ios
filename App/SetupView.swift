import SwiftUI

struct WelcomeView: View {
    let onSetup: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            Spacer()
            Text("/").font(.system(size: 54, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                .frame(width: 84, height: 84).background(.tint, in: .rect(cornerRadius: 20)).accessibilityHidden(true)
            Text("Stop typing the same things").font(.largeTitle.bold())
            VStack(alignment: .leading, spacing: 20) {
                point("hand.tap", "One tap types it", "Your address, your sign-off, the answer you give ten times a day.")
                point("square.grid.2x2", "In every app", "Messages, Mail, WhatsApp, your browser: it is a keyboard.")
                point("lock", "What you type stays here", "It never asks for Full Access, so iOS keeps this keyboard off the internet.")
            }
            Spacer()
            Button { dismiss(); onSetup() } label: { Text("Turn on the keyboard").fontWeight(.semibold).frame(maxWidth: .infinity).padding(.vertical, 6) }
                .buttonStyle(.borderedProminent).controlSize(.large).accessibilityIdentifier("welcome-setup")
            Button("Not now") { dismiss() }.frame(maxWidth: .infinity).padding(.bottom, 8)
        }
        .padding(.horizontal, 26)
        .frame(maxWidth: 560)
        .presentationDragIndicator(.visible)
    }

    private func point(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol).font(.title2).foregroundStyle(.tint).frame(width: 34)
            VStack(alignment: .leading, spacing: 2) { Text(title).font(.headline); Text(text).font(.subheadline).foregroundStyle(.secondary) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Turning the keyboard on, with Settings one tap away, and seeing here that it worked.
struct SetupView: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @State private var on = KeyboardState.isOn

    var body: some View {
        List {
            Section {
                step(1, "Open Settings with the button below.")
                VStack(alignment: .leading, spacing: 4) {
                    step(2, "Tap Keyboards, then turn on Slashtype.")
                    Text("No Keyboards there? Choose Apps, then Slashtype, then Keyboards.").font(.subheadline).foregroundStyle(.secondary).padding(.leading, 32)
                }
                step(3, "Come back here.")
                if on {
                    Label("The keyboard is on", systemImage: "checkmark.circle.fill").foregroundStyle(.green).fontWeight(.semibold)
                } else {
                    Button { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } } label: {
                        Text("Open Settings").fontWeight(.semibold).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large).listRowSeparator(.hidden).accessibilityIdentifier("open-settings")
                }
            } footer: { Text("You are never asked for Full Access. Without it, iOS gives a keyboard no internet, so what you type cannot leave your iPhone.") }
            Section {
                Label("In any app, touch and hold the globe key and choose Slashtype.", systemImage: "globe")
                Label("Touch and hold a snippet to read it. Tap to type it.", systemImage: "hand.tap")
                NavigationLink(value: LibraryView.Place.practice) { Text("Try it now").fontWeight(.semibold) }
            } header: { Text("Then, to use it") }
            Section {
                NavigationLink { SafariView() } label: { Label("Keywords in Safari", systemImage: "safari") }
            } footer: { Text("On web pages you keep the keyboard you have: type a keyword in a text field and its text is there.") }
        }
        .navigationTitle("Turn on the keyboard")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: phase) { _, now in if now == .active { on = KeyboardState.isOn } }
    }

    private func step(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(verbatim: String(n)).font(.headline.monospacedDigit()).foregroundStyle(.tint).frame(width: 18)
            Text(text)
        }
    }
}

/// A chat with nobody, to try the keyboard in: nothing written here is kept or sent.
struct PracticeView: View {
    /// Called when a message that went out was one of the person's snippets, whole.
    let worked: () -> Void
    @Environment(Library.self) private var library
    private struct Bubble: Identifiable { let id = UUID(); let mine: Bool; let text: String }
    @State private var bubbles = [Bubble(mine: false, text: Seller.pictured?.asks.first ?? String(localized: "Hi! We are nearly there. What was your address again?"))]
    @State private var draft = ""
    @FocusState private var writing: Bool

    init(worked: @escaping () -> Void = {}) { self.worked = worked }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(bubbles) { b in
                        Text(b.text).padding(.horizontal, 14).padding(.vertical, 9)
                            .foregroundStyle(b.mine ? .white : .primary)
                            .background(b.mine ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(.secondarySystemBackground)), in: .rect(cornerRadius: 18))
                            .frame(maxWidth: .infinity, alignment: b.mine ? .trailing : .leading)
                            .padding(b.mine ? .leading : .trailing, 56)
                    }
                }
                .padding(16)
            }
            .onChange(of: bubbles.count) { _, _ in withAnimation { reader.scrollTo(bubbles.last?.id) } }
        }
        .safeAreaInset(edge: .bottom) {
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Hold the globe key, choose Slashtype", text: $draft, axis: .vertical)
                    .lineLimit(1 ... 6).focused($writing).submitLabel(.send)
                    // As in a chat where Return sends. A busy phone reports a snippet and the Return after it in one go.
                    .onChange(of: draft) { old, new in if new.hasSuffix("\n"), new.count > old.count { draft = String(new.dropLast()); send() } }
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 20)).accessibilityIdentifier("practice")
                Button("Send", systemImage: "arrow.up.circle.fill") { send() }
                .labelStyle(.iconOnly).font(.system(size: 32)).disabled(draft.isEmpty).accessibilityIdentifier("send")
            }
            .padding(.horizontal, 12).padding(.vertical, 8).background(.bar)
        }
        .navigationTitle("Try it")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { writing = true }
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        bubbles.append(Bubble(mine: true, text: text)); draft = ""
        if library.shared.all.contains(where: { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) == text }) { worked() }
        if let asks = Seller.pictured?.asks, bubbles.count / 2 < asks.count { bubbles.append(Bubble(mine: false, text: asks[bubbles.count / 2])) }
    }
}
