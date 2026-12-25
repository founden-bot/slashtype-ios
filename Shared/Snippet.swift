import Foundation

/// One saved text and the keyword that types it.
struct Snippet: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var keyword: String
    var name = ""
    var text: String

    /// What a list or a tile calls it: its name, else its own first words.
    var title: String {
        if !name.isEmpty { return name }
        if let line = text.split(whereSeparator: \.isNewline).first(where: { !$0.allSatisfy(\.isWhitespace) }), !line.hasPrefix("{") { return String(line.prefix(40)) }
        let bare = keyword.drop { !$0.isLetter && !$0.isNumber }
        return bare.isEmpty ? keyword : bare.prefix(1).uppercased() + bare.dropFirst()
    }

    /// The text on one line, for a preview.
    var preview: String {
        text.prefix(160).split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return true }
        return [keyword, name, text].contains { $0.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}

/// What the app and the keyboard share: one file in the App Group's folder. The app writes it; the keyboard only reads
/// it, which iOS allows a keyboard that asks for no Full Access. Nothing here ever leaves the device by the keyboard:
/// iOS gives it no network.
struct SharedLibrary: Codable, Equatable {
    static let group = "group.co.slashtype.ios"
    /// How many snippets the free app keeps on the phone itself.
    static let freeLimit = 10

    var snippets: [Snippet] = []
    /// A connected Slashtype library, as last read; its snippets are changed on slashtype.co or a Mac.
    var synced: [Snippet] = []
    var unlimited = false

    /// Everything the keyboard offers: the phone's own first, and one snippet per keyword.
    var all: [Snippet] {
        var seen = Set<String>()
        return (snippets + synced).filter { seen.insert($0.keyword).inserted }
    }

    static var file: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent("library.json")
    }

    /// Nil when there is no file yet, or it cannot be read.
    static func load(from url: URL? = file) -> SharedLibrary? {
        if let carried = Carried.here { return SharedLibrary(snippets: carried.snippets.map { Snippet(keyword: $0.keyword, name: $0.name, text: $0.text) }) }
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SharedLibrary.self, from: data)
    }

    func save(to url: URL? = file) throws {
        if Carried.here != nil { return }
        guard let url else { throw CocoaError(.fileNoSuchFile) }
        try JSONEncoder().encode(self).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

/// Only on this branch, for a lent iPhone that signs the app again and so gives it no App Group: the snippets and the
/// buyer's questions stand in a file inside the app and inside the keyboard. Everything else is version 1.0 as sold.
struct Carried: Decodable {
    struct One: Decodable { let name: String, keyword: String, text: String }
    let asks: [String], snippets: [One]
    static let here: Carried? = Bundle.main.url(forResource: "carried", withExtension: "json")
        .flatMap { try? JSONDecoder().decode(Carried.self, from: Data(contentsOf: $0)) }
}
