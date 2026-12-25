import SwiftUI

/// Ready starter replies for common daily uses (online sellers and short-term rental hosts), in six languages.
struct ReadyAnswers: Decodable {
    struct Answer: Decodable, Identifiable { let name: String, keyword: String, text: String; var id: String { keyword } }
    let title: String, row: String, lead: String, folder: String, add: String
    let answers: [Answer]

    private static func load(_ resource: String) -> [String: ReadyAnswers] {
        Bundle.main.url(forResource: resource, withExtension: "json")
            .flatMap { try? JSONDecoder().decode([String: ReadyAnswers].self, from: Data(contentsOf: $0)) } ?? [:]
    }

    static let all: [String: ReadyAnswers] = load("Answers")
    static let allHosts: [String: ReadyAnswers] = load("HostAnswers")

    /// Seller replies in the language the app is shown in, or nil where there are none.
    static let mine = Bundle.main.preferredLocalizations.first.flatMap { all[$0] }
    /// Short-term rental host replies in the language the app is shown in, or nil where there are none.
    static let hostsMine = Bundle.main.preferredLocalizations.first.flatMap { allHosts[$0] }
}

/// The list of them, each with a tick: as many as the free app has room for are ticked from the start.
struct ReadyAnswersView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<String> = []
    @State private var full = false
    let ready: ReadyAnswers
    var storageKey: String = "answersAdded"
    /// Called once they are in the library.
    let done: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(ready.answers) { a in
                        let on = chosen.contains(a.id)
                        Button { choose(a) } label: {
                            HStack(alignment: .top, spacing: 14) {
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? Color.brand : Color.secondary)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(verbatim: a.name).font(.headline).foregroundStyle(Color.primary)
                                    Text(verbatim: a.text.replacingOccurrences(of: "{cursor}", with: "")).font(.subheadline).foregroundStyle(Color.secondary)
                                }
                            }
                            .contentShape(.rect)
                        }
                        .accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("answer-" + a.keyword)
                    }
                } header: { Text(verbatim: ready.lead).font(.subheadline).foregroundStyle(Color.secondary).textCase(nil).padding(.bottom, 6) }
            }
            .safeAreaInset(edge: .bottom) {
                Button { add() } label: { Text(verbatim: ready.add).fontWeight(.semibold).frame(maxWidth: .infinity).padding(.vertical, 6) }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(chosen.isEmpty).accessibilityIdentifier("add-answers")
                    .padding(.horizontal, 20).padding(.vertical, 10).background(.bar)
            }
            .navigationTitle(Text(verbatim: ready.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .sheet(isPresented: $full) { PaywallView(reachedLimit: true) }
            .onAppear { if chosen.isEmpty { chosen = Set(ready.answers.prefix(room).map(\.id)) } }
        }
    }

    private var room: Int { library.shared.unlimited ? ready.answers.count : library.left }

    private func choose(_ a: ReadyAnswers.Answer) {
        if chosen.remove(a.id) != nil { return }
        if chosen.count < room { chosen.insert(a.id) } else { full = true }
    }

    /// In a folder of their own, first in the list and in this order.
    private func add() {
        for a in ready.answers.reversed() where chosen.contains(a.id) {
            var s = Snippet(keyword: a.keyword, name: a.name, text: a.text, folder: ready.folder)
            if library.problem(keyword: s.keyword, for: s.id) != nil { s.keyword = library.freeKeyword(name: s.name, text: s.text, for: s.id) }
            library.put(s)
        }
        UserDefaults.standard.set(true, forKey: storageKey)
        done()
        dismiss()
    }
}
