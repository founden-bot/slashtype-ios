import Foundation
import Observation

/// The snippets on this phone, and the ones read from a connected Slashtype library. Every change is written at once to
/// the file the keyboard reads.
@MainActor
@Observable
final class Library {
    private(set) var shared: SharedLibrary
    /// Set when the file could not be written, so nothing is lost silently.
    private(set) var saveFailed = false

    init() {
        let samples = UserDefaults.standard.bool(forKey: "samples")
        #if DEBUG
        if let folder = SharedLibrary.file?.deletingLastPathComponent() {
            try? String(max(1, UserDefaults.standard.integer(forKey: "height"))).write(to: folder.appendingPathComponent("height"), atomically: true, encoding: .utf8)
        }
        #endif
        if samples { shared = SharedLibrary(snippets: Self.pictured); try? shared.save(); return }
        if let read = SharedLibrary.load() { shared = read; return }
        // A library that is there but cannot be read is set aside, never written over.
        if let file = SharedLibrary.file, FileManager.default.fileExists(atPath: file.path) {
            try? FileManager.default.moveItem(at: file, to: file.deletingLastPathComponent().appendingPathComponent("library-unread-\(Int(Date().timeIntervalSince1970)).json"))
        }
        shared = SharedLibrary(snippets: Self.first)
        save()
    }

    var snippets: [Snippet] { shared.snippets }
    var synced: [Snippet] { shared.synced.filter { s in !shared.snippets.contains { $0.keyword == s.keyword } } }
    var left: Int { max(0, SharedLibrary.freeLimit - shared.snippets.count) }
    var canAdd: Bool { shared.unlimited || left > 0 }

    /// Why this keyword cannot be used, or nil.
    func problem(keyword: String, for id: UUID) -> String? {
        if keyword.contains(where: \.isWhitespace) { return String(localized: "A keyword has no spaces.") }
        if keyword.count < 2 { return String(localized: "Use at least two characters, such as /x.") }
        if keyword.count > KeywordRule.maxLength { return String(localized: "Use at most 64 characters.") }
        if shared.snippets.contains(where: { $0.keyword == keyword && $0.id != id }) { return String(localized: "You already have a snippet with this keyword.") }
        return nil
    }

    /// A keyword for a snippet that was given none: from its name or its first word, and free.
    func freeKeyword(name: String, text: String, for id: UUID) -> String {
        let source = (name.isEmpty ? text : name).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        let word = source.split { !$0.isLetter && !$0.isNumber }.first.map { String($0.prefix(12)) } ?? "text"
        let base = "/" + (word.count < 2 ? word + "text" : word)
        var keyword = base, n = 2
        while problem(keyword: keyword, for: id) != nil, n < 1000 { keyword = base + String(n); n += 1 }
        return keyword
    }

    func put(_ snippet: Snippet) {
        if let i = shared.snippets.firstIndex(where: { $0.id == snippet.id }) { shared.snippets[i] = snippet } else { shared.snippets.insert(snippet, at: 0) }
        save()
    }

    func delete(_ snippet: Snippet) { shared.snippets.removeAll { $0.id == snippet.id }; save() }
    func move(from: IndexSet, to: Int) { shared.snippets.move(fromOffsets: from, toOffset: to); save() }
    func set(unlimited: Bool) { if shared.unlimited != unlimited { shared.unlimited = unlimited; save() } }
    func set(synced: [Snippet]) { if shared.synced != synced { shared.synced = synced; save() } }

    private func save() {
        do { try shared.save(); saveFailed = false } catch { saveFailed = true }
    }

    /// What a new library holds, ready to use as it is.
    private static var first: [Snippet] {
        [Snippet(keyword: "/late", name: String(localized: "Running late"), text: String(localized: "Running about 10 minutes late, sorry! See you soon.")),
         Snippet(keyword: "/thanks", name: String(localized: "Thank you"), text: String(localized: "Thank you so much, I really appreciate it!")),
         Snippet(keyword: "/today", name: String(localized: "Today's date"), text: "{date}")]
    }

    /// The library in the App Store pictures: invented people and places.
    private static var pictured: [Snippet] {
        [Snippet(keyword: "/addr", name: String(localized: "Home address"), text: "48 Maple Street, Apt 3\nPortland, OR 97205"),
         Snippet(keyword: "/late", name: String(localized: "Running late"), text: String(localized: "Running about 10 minutes late, sorry! See you soon.")),
         Snippet(keyword: "/email", name: String(localized: "My email"), text: "emma.stone.studio@example.com"),
         Snippet(keyword: "/meet", name: String(localized: "Book a call"), text: String(localized: "Pick any time that suits you here:") + " cal.example.com/emma"),
         Snippet(keyword: "/pay", name: String(localized: "Payment details"), text: String(localized: "You can pay by transfer to:") + "\nMaple Studio LLC\nDE12 3456 7890 1234 5678 90"),
         Snippet(keyword: "/thanks", name: String(localized: "Thank you"), text: String(localized: "Thank you so much, I really appreciate it!")),
         Snippet(keyword: "/sig", name: String(localized: "Sign-off"), text: String(localized: "Kind regards,") + "\nEmma\nMaple Studio"),
         Snippet(keyword: "/today", name: String(localized: "Today's date"), text: "{date}")]
    }
}
