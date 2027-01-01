import StoreKit
import SwiftUI

/// The first screen: every snippet, the way to add one, and, until the keyboard is on, how to turn it on.
struct LibraryView: View {
    @Environment(Library.self) private var library
    @Environment(Cloud.self) private var cloud
    @Environment(Shop.self) private var shop
    @Environment(\.scenePhase) private var phase
    @Environment(\.requestReview) private var requestReview
    @AppStorage("welcomed") private var welcomed = false
    @AppStorage("answersAdded") private var answersAdded = false
    @AppStorage("hostAnswersAdded") private var hostAnswersAdded = false
    @State private var query = ""
    @State private var editing: Snippet?
    @State private var filling: Snippet?
    @State private var sheet: Sheet?
    @State private var keyboardOn = KeyboardState.isOn
    /// New Year's wishes and the like, at their time of year.
    @State private var occasion = Occasion.now()
    /// Set once a snippet was seen to work in the practice chat.
    @State private var worked = false
    @AppStorage("askedAfterPractice") private var askedAfterPractice = false
    /// Of any kind: a place, or a snippet of the connected library.
    @State private var path = NavigationPath()
    @State private var chosen: String?
    @State private var files = false
    @State private var exchange: ReplyExchange?
    @State private var pending: ReplyExchange?
    @State private var opening: Task<Void, Never>?
    private var presenting: Bool { sheet != nil || editing != nil || filling != nil || files || exchange != nil }

    enum Sheet: String, Identifiable { case welcome, paywall, offer, settings, answers, hostAnswers, wishes; var id: String { rawValue } }
    enum Place: String, Hashable { case setup, practice, computer }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if query.isEmpty { top }
                if query.isEmpty, folder == nil, let occasion {
                    Section { pack(occasion.ready, symbol: occasion.occasion.symbol) { sheet = .wishes }.accessibilityIdentifier("wishes") }
                }
                if library.saveFailed {
                    Label("Your last change could not be saved. Check that this iPhone has free space.", systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                }
                if query.isEmpty, !library.folders.isEmpty {
                    Section { FolderBar(chosen: Binding(get: { folder }, set: { chosen = $0 })) }
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)).listRowBackground(Color.clear)
                }
                Section {
                    ForEach(library.snippets.filter(shows)) { s in
                        let hasBlanks = !BlankFill.uniqueBlanks(in: s.text).isEmpty
                        Button {
                            if hasBlanks { filling = s } else { editing = s }
                        } label: { Row(snippet: s) }
                            .swipeActions { Button("Delete", systemImage: "trash", role: .destructive) { library.delete(s) } }
                            .contextMenu {
                                if hasBlanks {
                                    Button("Use for a customer", systemImage: "person.text.rectangle") { filling = s }
                                    Button("Edit snippet", systemImage: "pencil") { editing = s }
                                }
                                if !library.folders.isEmpty {
                                    Picker("Folder", selection: Binding(get: { s.folder }, set: { var moved = s; moved.folder = $0; library.put(moved) })) {
                                        Text("None").tag(String?.none)
                                        ForEach(library.folders, id: \.self) { Text(verbatim: $0).tag(String?.some($0)) }
                                    }
                                }
                            }
                    }
                    .onMove(perform: query.isEmpty && folder == nil ? { library.move(from: $0, to: $1) } : nil)
                } header: {
                    HStack {
                        Text("Your snippets")
                        Spacer()
                        if !library.shared.unlimited { Text("\(library.snippets.count) of \(SharedLibrary.freeLimit) free").monospacedDigit() }
                    }
                }
                if query.isEmpty, folder == nil, library.canAdd,
                   (!answersAdded && ReadyAnswers.mine != nil) || (!hostAnswersAdded && ReadyAnswers.hostsMine != nil) {
                    Section {
                        if !answersAdded, let ready = ReadyAnswers.mine {
                            pack(ready, symbol: "tag") { sheet = .answers }.accessibilityIdentifier("answers")
                        }
                        if !hostAnswersAdded, let ready = ReadyAnswers.hostsMine {
                            pack(ready, symbol: "house") { sheet = .hostAnswers }.accessibilityIdentifier("host-answers")
                        }
                    }
                }
                if cloud.isConnected {
                    Section {
                        ForEach(library.synced.filter(shows)) { s in
                            NavigationLink(value: s) { Row(snippet: s) }
                        }
                    } header: { Text("From your Slashtype library") } footer: {
                        Text(cloud.trouble ?? String(localized: "Edit library snippets on your computer."))
                    }
                }
            }
            .overlay {
                if !query.isEmpty, !(library.snippets + library.synced).contains(where: { $0.matches(query) }) { ContentUnavailableView.search(text: query) }
            }
            .navigationTitle("Slashtype")
            .navigationDestination(for: Place.self) { place in
                switch place {
                case .setup: SetupView()
                case .practice: PracticeView { worked = true }
                case .computer: CopySnippets()
                }
            }
            .navigationDestination(for: Snippet.self) { SyncedView(snippet: $0) }
            .searchable(text: $query, prompt: "Search")
            .refreshable { await cloud.read() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { sheet = .settings }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Share replies", systemImage: "square.and.arrow.up") { exchange = ReplyExchange(mode: .send) }
                            .disabled(library.snippets.isEmpty)
                        Button("Import replies", systemImage: "square.and.arrow.down") { files = true }
                    } label: { Label("Reply files", systemImage: "ellipsis.circle") }
                    .accessibilityIdentifier("reply-files")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New snippet", systemImage: "plus") { write() }
                    .accessibilityIdentifier("new")
                }
            }
            .sheet(item: $editing) { s in EditorView(snippet: s, isNew: !library.snippets.contains { $0.id == s.id }) }
            .sheet(item: $filling) { s in
                FillReplyView(snippet: s) {
                    Task { @MainActor in editing = s }
                }
            }
            .sheet(item: $sheet) { which in
                switch which {
                case .welcome: WelcomeView { path = NavigationPath([Place.setup]) }
                case .paywall: PaywallView(reachedLimit: true)
                case .offer: PaywallView(reachedLimit: false, fromTheStore: true)
                case .settings: SettingsView()
                case .answers: if let ready = ReadyAnswers.mine { ReadyAnswersView(ready: ready, storageKey: "answersAdded") { chosen = ready.folder } }
                case .hostAnswers: if let ready = ReadyAnswers.hostsMine { ReadyAnswersView(ready: ready, storageKey: "hostAnswersAdded") { chosen = ready.folder } }
                case .wishes: if let o = Occasion.now(evenIfAdded: true) { ReadyAnswersView(ready: o.ready, storageKey: o.key) { chosen = o.ready.folder; occasion = nil } }
                }
            }
        }
        .fileImporter(isPresented: $files, allowedContentTypes: [ReplyFile.type, .json]) { result in
            switch result {
            case .success(let url): openFile(url)
            case .failure: pending = ReplyExchange(mode: .unreadable)
            }
        }
        .sheet(item: $exchange) { item in
            ReplyExchangeView(exchange: item) { path = NavigationPath(); query = ""; chosen = nil }
        }
        // Never navigate away from an unfinished edit or replace a selection
        // because another document arrived from Files.
        .onChange(of: !presenting && pending != nil) { _, ready in
            if ready { exchange = pending; pending = nil }
        }
        .onAppear {
            if let place = UserDefaults.standard.string(forKey: "open") {
                welcomed = true
                if let p = Place(rawValue: place) { path = NavigationPath([p]) }
                if let s = Sheet(rawValue: place) { sheet = s }
                if place == "new" { editing = Snippet(keyword: "", text: "") }
                if place == "snippet" { editing = library.snippets.first { $0.enter == true } }
            } else if !welcomed { welcomed = true; sheet = .welcome }
        }
        .onChange(of: phase) { _, now in if now == .active { keyboardOn = KeyboardState.isOn; occasion = Occasion.now() } }
        // Bought on the App Store page: the offer opens, and Apple's own question over it.
        .onChange(of: shop.asked, initial: true) { _, asked in if asked { welcomed = true; sheet = .offer } }
        // slashtype://wishes, the address an event on the App Store opens.
        .onOpenURL { url in
            if url.isFileURL {
                // A new installation opened from Files should first show the
                // replies that brought the person here. Setup stays on Home.
                welcomed = true
                if sheet == .welcome { sheet = nil }
                openFile(url)
            }
            else if url.host() == "wishes", Occasion.now(evenIfAdded: true) != nil { welcomed = true; path = NavigationPath(); sheet = .wishes }
        }
        // Back from a practice where a snippet was typed whole: the moment to ask what the person thinks of it. iOS decides
        // whether it shows, and asks at most three times a year.
        .onChange(of: path.isEmpty) { _, back in
            guard back, worked, !askedAfterPractice, !UserDefaults.standard.bool(forKey: "samples") else { return }
            askedAfterPractice = true
            Task { try? await Task.sleep(for: .milliseconds(700)); requestReview() }
        }
    }

    private func openFile(_ url: URL) {
        opening?.cancel()
        pending = nil
        opening = Task {
            let mode: ReplyExchange.Mode
            do { mode = .receive(try await ReplyFile.read(url)) }
            catch { mode = .unreadable }
            if !Task.isCancelled { pending = ReplyExchange(mode: mode) }
        }
    }

    /// A row that offers ready texts.
    private func pack(_ ready: ReadyAnswers, symbol: String, open: @escaping () -> Void) -> some View {
        Button(action: open) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: ready.title).foregroundStyle(Color.primary)
                    Text(verbatim: ready.row).font(.subheadline).foregroundStyle(Color.secondary)
                }
            } icon: { Image(systemName: symbol) }
        }
    }

    private func write(_ text: String = "") {
        if library.canAdd || cloud.isConnected { editing = Snippet(keyword: "", text: text, folder: folder) } else { sheet = .paywall }
    }

    /// The folder being looked at, as long as it is there. A search goes through all of them.
    private var folder: String? { chosen.flatMap { library.folders.contains($0) ? $0 : nil } }
    private func shows(_ s: Snippet) -> Bool { query.isEmpty ? folder == nil || s.folder == folder : s.matches(query) }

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
            if !library.snippets.isEmpty {
                NavigationLink(value: Place.computer) { ComputerLabel() }
                    .accessibilityIdentifier("computer")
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
        let blankCount = BlankFill.uniqueBlanks(in: snippet.text).count
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(snippet.title).font(.headline).foregroundStyle(Color.primary).lineLimit(1)
                Spacer(minLength: 8)
                if blankCount > 0 {
                    Text("\(blankCount) \(blankCount == 1 ? String(localized: "blank") : String(localized: "blanks"))")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color(.tertiarySystemFill), in: .capsule)
                }
                Text(snippet.keyword).font(.subheadline.monospaced().weight(.semibold)).foregroundStyle(Color.brand).lineLimit(1)
            }
            if snippet.preview != snippet.title { Text(snippet.preview).font(.subheadline).foregroundStyle(Color.secondary).lineLimit(1) }
        }
        .padding(.vertical, 2)
        .contentShape(.rect)
    }
}

/// A snippet of the connected library, as it is: this phone reads it and never changes the remote library,
/// while still letting a phone-only user fill its blanks safely for one customer or make an editable local copy.
struct SyncedView: View {
    @Environment(Library.self) private var library
    let snippet: Snippet
    @State private var editingCopy: Snippet?
    @State private var paywall = false
    private var now: Snippet { library.shared.synced.first { $0.keyword == snippet.keyword } ?? snippet }
    private var hasBlanks: Bool { !BlankFill.uniqueBlanks(in: snippet.text).isEmpty }

    var body: some View {
        List {
            if hasBlanks {
                FillReplySections(snippet: snippet)
            }
            Section { Text(snippet.text).textSelection(.enabled) } header: { Text(snippet.keyword).textCase(nil).font(.subheadline.monospaced()) }
            Section {
                FolderRow(folder: Binding(get: { now.folder }, set: { f in library.change(synced: snippet.keyword) { $0.folder = f } }), known: library.folders)
                Toggle("Press Return after it", isOn: Binding(get: { now.enter == true }, set: { on in library.change(synced: snippet.keyword) { $0.enter = on ? true : nil } }))
            } footer: {
                if hasBlanks {
                    Text("Snippets with blanks wait for you to check the details before sending.")
                } else {
                    Text("For a message that goes out with the same tap, in apps where Return sends.")
                }
            }
            Section {
                if !hasBlanks {
                    Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = snippet.text }
                }
                Button("Edit a copy on this iPhone", systemImage: "square.and.pencil") {
                    if library.canAdd {
                        let copyKeyword = library.problem(keyword: snippet.keyword, for: UUID()) == nil
                            ? snippet.keyword
                            : library.freeKeyword(name: snippet.name, text: snippet.text, for: UUID())
                        editingCopy = Snippet(keyword: copyKeyword, name: snippet.name, text: snippet.text, enter: now.enter, folder: now.folder)
                    } else {
                        paywall = true
                    }
                }
                .accessibilityIdentifier("edit-synced-copy")
            }
        }
        .navigationTitle(snippet.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingCopy) { copy in EditorView(snippet: copy, isNew: true, localOnly: true) }
        .sheet(isPresented: $paywall) { PaywallView(reachedLimit: true) }
    }
}
