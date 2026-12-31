import StoreKit
import SwiftUI

/// Writing a snippet: its text first, since that is what the person came with; the name and the keyword can be left out.
struct EditorView: View {
    @Environment(Library.self) private var library
    @Environment(Cloud.self) private var cloud
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    @AppStorage("askedForReview") private var askedForReview = false
    @State var snippet: Snippet
    @State private var problem: String?
    @State private var saving = false
    @State private var notice: String?
    @State private var makingBlanks = false
    @FocusState private var focus: Field?
    /// As it was when the editor opened: saving puts it in the library, and the editor stays as it is while it closes.
    @State private var isNew: Bool
    private let localOnly: Bool
    private let initial: Snippet

    enum Field { case text, name, keyword }

    init(snippet: Snippet, isNew: Bool, localOnly: Bool = false) {
        _snippet = State(initialValue: snippet)
        _isNew = State(initialValue: isNew)
        self.localOnly = localOnly
        initial = snippet
    }

    private var blanks: [BlankField] { BlankFill.uniqueBlanks(in: snippet.text) }
    private var isDirty: Bool { snippet.text != initial.text || snippet.name != initial.name || snippet.keyword != initial.keyword || snippet.enter != initial.enter || snippet.folder != initial.folder }

    var body: some View {
        NavigationStack {
            Form {
                if isNew { Section { ideas } header: { Text("Start with") }.listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0)).listRowBackground(Color.clear) }
                Section {
                    TextField("Text you type again and again", text: $snippet.text, axis: .vertical)
                        .lineLimit(5 ... 14).focused($focus, equals: .text).accessibilityIdentifier("text")
                    if !snippet.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button {
                            makingBlanks = true
                        } label: {
                            Label("Turn a detail into a blank", systemImage: "rectangle.and.pencil.and.ellipsis")
                        }
                        .accessibilityIdentifier("make-blank")
                    }
                } header: { Text("Text") } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Menu {
                            Button("Fill-in blank [name]", systemImage: "square.and.pencil") { snippet.text += "[name]" }
                            Button("Today's date", systemImage: "calendar") { snippet.text += "{date}" }
                            Button("The time", systemImage: "clock") { snippet.text += "{time}" }
                            Button("Where the cursor stays", systemImage: "character.cursor.ibeam") { snippet.text += "{cursor}" }
                        } label: { Label("Add a blank, date, time or cursor", systemImage: "plus.circle").font(.footnote) }
                        .padding(.top, 4)
                        if !blanks.isEmpty {
                            Text("Asked each time: \(blanks.map(\.raw).joined(separator: ", ")). Saved blank so customer details never overwrite this snippet.")
                                .font(.footnote)
                                .accessibilityIdentifier("editor-blanks-summary")
                        }
                    }
                }
                Section {
                    Toggle("Press Return after it", isOn: Binding(get: { snippet.enter == true }, set: { snippet.enter = $0 ? true : nil })).accessibilityIdentifier("enter")
                } footer: {
                    if !blanks.isEmpty {
                        Text("Snippets with blanks wait for you to check the details before sending.")
                    } else {
                        Text("For a message that goes out with the same tap, in apps where Return sends.")
                    }
                }
                Section {
                    TextField("Name, such as Home address", text: $snippet.name).focused($focus, equals: .name).accessibilityIdentifier("name")
                    TextField(suggested, text: $snippet.keyword)
                        .font(.body.monospaced()).textInputAutocapitalization(.never).autocorrectionDisabled().focused($focus, equals: .keyword).accessibilityIdentifier("keyword")
                    FolderRow(folder: $snippet.folder, known: library.folders)
                } header: { Text("Name and keyword") } footer: {
                    if let problem { Text(problem).foregroundStyle(.red) } else { Text("Type the keyword on the Slashtype keyboard and it becomes the text. Leave it empty and we choose one.") }
                }
                if !isNew { Section { Button("Delete snippet", role: .destructive) { library.delete(snippet); dismiss() } } }
            }
            .navigationTitle(isNew ? "New snippet" : "Snippet")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(isDirty)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(snippet.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || saving).accessibilityIdentifier("save")
                }
            }
            .sheet(isPresented: $makingBlanks) { MakeReusableView(text: $snippet.text) }
            .onAppear { if isNew, snippet.text.isEmpty, !UserDefaults.standard.bool(forKey: "samples") { focus = .text } }
            .alert("Saved on your iPhone", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil; dismiss() } })) { Button("OK") {} } message: { Text(notice ?? "") }
        }
    }

    private var suggested: String { library.freeKeyword(name: snippet.name, text: snippet.text.isEmpty ? "keyword" : snippet.text, for: snippet.id) }

    private struct Idea: Identifiable { let id: String; let symbol: String; let name: String; let text: String }
    private var ideaList: [Idea] {
        [Idea(id: Keywords.own("/addr"), symbol: "house", name: String(localized: "Home address"), text: ""),
         Idea(id: Keywords.own("/email"), symbol: "envelope", name: String(localized: "My email"), text: ""),
         Idea(id: Keywords.own("/phone"), symbol: "phone", name: String(localized: "Phone number"), text: ""),
         Idea(id: Keywords.own("/pay"), symbol: "creditcard", name: String(localized: "Payment details"), text: String(localized: "You can pay by transfer to:") + "\n"),
         Idea(id: Keywords.own("/meet"), symbol: "calendar", name: String(localized: "Book a call"), text: String(localized: "Pick any time that suits you here:") + " "),
         Idea(id: Keywords.own("/sig"), symbol: "signature", name: String(localized: "Sign-off"), text: String(localized: "Kind regards,") + "\n"),
         Idea(id: Keywords.own("/reply"), symbol: "arrowshape.turn.up.left", name: String(localized: "Quick reply"), text: String(localized: "Thanks for your message! I will get back to you today."))]
    }

    private var ideas: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(ideaList) { idea in
                    Button {
                        snippet.name = idea.name
                        snippet.text = idea.text
                        snippet.keyword = library.problem(keyword: idea.id, for: snippet.id) == nil ? idea.id : ""
                        focus = .text
                    } label: { Label(idea.name, systemImage: idea.symbol).font(.subheadline.weight(.medium)) }
                    .buttonStyle(.bordered).buttonBorderShape(.capsule)
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
    }

    private func save() async {
        var s = snippet
        s.name = s.name.trimmingCharacters(in: .whitespacesAndNewlines)
        s.keyword = s.keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.keyword.isEmpty { s.keyword = suggested }
        if let found = library.problem(keyword: s.keyword, for: s.id) { problem = found; return }
        saving = true
        defer { saving = false }
        if isNew, !localOnly, cloud.isConnected {
            // A connected library takes the snippet, so the person's Macs type it too; the phone keeps it when it cannot.
            guard let reason = await cloud.add(s) else { dismiss(); return }
            guard library.canAdd else { problem = reason; return }
            library.put(s)
            notice = reason
            return
        }
        library.put(s)
        dismiss()
        if isNew, library.snippets.count == 6, !askedForReview { askedForReview = true; requestReview() }
    }
}
