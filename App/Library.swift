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
        if samples {
            shared = SharedLibrary(snippets: Self.pictured)
            // What a connected library looks like, for the walk (UITests).
            if UserDefaults.standard.bool(forKey: "sample-library") { shared.synced = [Snippet(keyword: "/hours", name: "Opening hours", text: "We are open from 9 to 5, Monday to Friday.")] }
            try? shared.save()
            return
        }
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
    var folders: [String] { shared.folders }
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
        let base = Keywords.from(name.isEmpty ? text : name)
        var keyword = base, n = 2
        while problem(keyword: keyword, for: id) != nil, n < 1000 { keyword = base + String(n); n += 1 }
        return keyword
    }

    func put(_ snippet: Snippet) {
        if let i = shared.snippets.firstIndex(where: { $0.id == snippet.id }) { shared.snippets[i] = snippet } else { shared.snippets.insert(snippet, at: 0) }
        save()
    }

    /// Incoming files never flow into Cloud.add. A failed write leaves every
    /// existing reply intact and the full selection available to try again.
    func importReplies(_ selected: [Snippet]) throws {
        let next = try ReplyFile.adding(selected, to: shared)
        try next.save()
        shared = next
        saveFailed = false
    }

    func delete(_ snippet: Snippet) { shared.snippets.removeAll { $0.id == snippet.id }; save() }
    func move(from: IndexSet, to: Int) { shared.snippets.move(fromOffsets: from, toOffset: to); save() }
    func set(unlimited: Bool) { if shared.unlimited != unlimited { shared.unlimited = unlimited; save() } }
    /// What a snippet of the connected library does on this phone only: Return after it, and its folder.
    func change(synced keyword: String, _ edit: (inout Snippet) -> Void) {
        guard let i = shared.synced.firstIndex(where: { $0.keyword == keyword }) else { return }
        edit(&shared.synced[i])
        save()
    }
    func move(folder: String, to new: String?) { shared.move(folder: folder, to: new); save() }
    func set(synced: [Snippet]) { if shared.synced != synced { shared.synced = synced; save() } }

    private func save() {
        do { try shared.save(); saveFailed = false } catch { saveFailed = true }
    }

    /// What a new library holds, ready to use as it is.
    private static var first: [Snippet] {
        [Snippet(keyword: Keywords.own("/late"), name: String(localized: "Running late"), text: String(localized: "Running about 10 minutes late, sorry! See you soon.")),
         Snippet(keyword: Keywords.own("/thanks"), name: String(localized: "Thank you"), text: String(localized: "Thank you so much, I really appreciate it!")),
         Snippet(keyword: Keywords.own("/today"), name: String(localized: "Today's date"), text: "{date}")]
    }

    /// The library in the App Store pictures: invented people and places, other languages' from store/samples.json.
    private static var pictured: [Snippet] {
        if let seller = Seller.pictured { return seller.snippets.map { Snippet(keyword: $0.keyword, name: $0.name, text: $0.text) } }
        let own = ProcessInfo.processInfo.environment["SAMPLES"].flatMap { try? JSONDecoder().decode([String].self, from: Data($0.utf8)) } ?? []
        func text(_ n: Int, _ english: String) -> String { own.indices.contains(n) ? own[n] : english }
        let work = String(localized: "Work"), personal = String(localized: "Personal")
        return [Snippet(keyword: Keywords.own("/addr"), name: String(localized: "Home address"), text: text(0, "48 Maple Street, Apt 3\nPortland, OR 97205"), folder: personal),
         Snippet(keyword: Keywords.own("/late"), name: String(localized: "Running late"), text: String(localized: "Running about 10 minutes late, sorry! See you soon."), folder: personal),
         Snippet(keyword: Keywords.own("/email"), name: String(localized: "My email"), text: text(1, "emma.stone.studio@example.com"), folder: personal),
         Snippet(keyword: Keywords.own("/meet"), name: String(localized: "Book a call"), text: text(2, String(localized: "Pick any time that suits you here:") + " cal.example.com/emma"), enter: true, folder: work),
         Snippet(keyword: Keywords.own("/pay"), name: String(localized: "Payment details"), text: text(3, String(localized: "You can pay by transfer to:") + "\nMaple Studio LLC\nDE12 3456 7890 1234 5678 90"), folder: work),
         Snippet(keyword: Keywords.own("/thanks"), name: String(localized: "Thank you"), text: String(localized: "Thank you so much, I really appreciate it!")),
         Snippet(keyword: Keywords.own("/sig"), name: String(localized: "Sign-off"), text: text(4, String(localized: "Kind regards,") + "\nEmma\nMaple Studio"), folder: work),
         Snippet(keyword: Keywords.own("/today"), name: String(localized: "Today's date"), text: "{date}")]
    }
}

/// The pictures for people who sell things: a buyer's questions and the replies kept for them (store/sellers.json).
struct Seller: Decodable {
    struct Reply: Decodable { let name: String, keyword: String, text: String }
    let asks: [String], snippets: [Reply]
    static let pictured = ProcessInfo.processInfo.environment["SELLER"].flatMap { try? JSONDecoder().decode(Seller.self, from: Data($0.utf8)) }
}
