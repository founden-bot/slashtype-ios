import SwiftUI

/// The first screen: every snippet, the way to add one, and, until the keyboard is on, how to turn it on.
struct LibraryView: View {
    @Environment(Library.self) private var library
    @Environment(Cloud.self) private var cloud
    @Environment(\.scenePhase) private var phase
    @AppStorage("welcomed") private var welcomed = false
    @State private var query = ""
    @State private var editing: Snippet?
    @State private var sheet: Sheet?
    @State private var keyboardOn = KeyboardState.isOn
    @State private var path: [Place] = []

    enum Sheet: String, Identifiable { case welcome, paywall, settings; var id: String { rawValue } }
    enum Place: String, Hashable { case setup, practice }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if query.isEmpty { top }
                if library.saveFailed {
                    Label("Your last change could not be saved. Check that this iPhone has free space.", systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                }
                Section {
                    ForEach(library.snippets.filter { $0.matches(query) }) { s in
                        Button { editing = s } label: { Row(snippet: s) }
                            .swipeActions { Button("Delete", systemImage: "trash", role: .destructive) { library.delete(s) } }
                    }
                    .onMove(perform: query.isEmpty ? { library.move(from: $0, to: $1) } : nil)
                } header: {
                    HStack {
                        Text("Your snippets")
                        Spacer()
                        if !library.shared.unlimited { Text("\(library.snippets.count) of \(SharedLibrary.freeLimit) free").monospacedDigit() }
                    }
                }
                if cloud.isConnected {
                    Section {
                        ForEach(library.synced.filter { $0.matches(query) }) { s in
                            NavigationLink(value: s) { Row(snippet: s) }
                        }
                    } header: { Text("From your Slashtype library") } footer: {
                        Text(cloud.trouble ?? String(localized: "The same snippets your Macs type. Change them on a Mac or on slashtype.co."))
                    }
                }
            }
            .overlay {
                if !query.isEmpty, !(library.snippets + library.synced).contains(where: { $0.matches(query) }) { ContentUnavailableView.search(text: query) }
            }
            .navigationTitle("Slashtype")
            .navigationDestination(for: Place.self) { place in
                switch place { case .setup: SetupView(); case .practice: PracticeView() }
            }
            .navigationDestination(for: Snippet.self) { SyncedView(snippet: $0) }
            .searchable(text: $query, prompt: "Search")
            .refreshable { await cloud.read() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { sheet = .settings }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New snippet", systemImage: "plus") { write() }
                    .accessibilityIdentifier("new")
                }
            }
            .sheet(item: $editing) { s in EditorView(snippet: s, isNew: !library.snippets.contains { $0.id == s.id }) }
            .sheet(item: $sheet) { which in
                switch which {
                case .welcome: WelcomeView { path = [.setup] }
                case .paywall: PaywallView(reachedLimit: true)
                case .settings: SettingsView()
                }
            }
        }
        .onAppear {
            if let place = UserDefaults.standard.string(forKey: "open") {
                welcomed = true
                if let p = Place(rawValue: place) { path = [p] }
                if let s = Sheet(rawValue: place) { sheet = s }
                if place == "new" { editing = Snippet(keyword: "", text: "") }
                if place == "snippet" { editing = library.snippets.first { $0.enter == true } }
            } else if !welcomed { welcomed = true; sheet = .welcome }
        }
        .onChange(of: phase) { _, now in if now == .active { keyboardOn = KeyboardState.isOn } }
    }

    private func write(_ text: String = "") {
        if library.canAdd || cloud.isConnected { editing = Snippet(keyword: "", text: text) } else { sheet = .paywall }
    }

    @ViewBuilder private var top: some View {
        Section {
            if keyboardOn {
                NavigationLink(value: Place.practice) {
                    Label("Try your keyboard", systemImage: "bubble.left.and.text.bubble.right")
                }
                .accessibilityIdentifier("try")
            } else {
                NavigationLink(value: Place.setup) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Turn on the keyboard").fontWeight(.semibold)
                            Text("One minute, and your snippets work in every app.").font(.subheadline).foregroundStyle(.secondary)
                        }
                    } icon: { Image(systemName: "keyboard").foregroundStyle(.white).padding(7).background(.tint, in: .rect(cornerRadius: 8)) }
                }
                .accessibilityIdentifier("setup")
            }
            // Apple's own Paste button: a tap on it hands over what was copied, and iOS asks nothing.
            HStack {
                Label("Save a text you copied", systemImage: "doc.on.clipboard")
                Spacer(minLength: 8)
                PasteButton(payloadType: String.self) { texts in
                    guard let text = texts.first(where: { !$0.allSatisfy(\.isWhitespace) }) else { return }
                    Task { @MainActor in write(text) }
                }
                .labelStyle(.titleOnly).buttonBorderShape(.capsule)
            }
        }
    }
}

struct Row: View {
    let snippet: Snippet
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(snippet.title).font(.headline).foregroundStyle(Color.primary).lineLimit(1)
                Spacer(minLength: 8)
                Text(snippet.keyword).font(.subheadline.monospaced().weight(.semibold)).foregroundStyle(Color.brand).lineLimit(1)
            }
            if snippet.preview != snippet.title { Text(snippet.preview).font(.subheadline).foregroundStyle(Color.secondary).lineLimit(1) }
        }
        .padding(.vertical, 2)
        .contentShape(.rect)
    }
}

/// A snippet of the connected library, as it is: this phone reads it and never changes it.
struct SyncedView: View {
    @Environment(Library.self) private var library
    let snippet: Snippet
    var body: some View {
        List {
            Section { Text(snippet.text).textSelection(.enabled) } header: { Text(snippet.keyword).textCase(nil).font(.subheadline.monospaced()) }
            Section {
                Toggle("Press Return after it", isOn: Binding(get: { library.shared.synced.first { $0.keyword == snippet.keyword }?.enter == true }, set: { library.set(enter: $0, synced: snippet.keyword) }))
            } footer: { Text("For a message that goes out with the same tap, in apps where Return sends.") }
            Section { Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = snippet.text } }
        }
        .navigationTitle(snippet.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
