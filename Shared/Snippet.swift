import Foundation

/// One saved text and the keyword that types it.
struct Snippet: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var keyword: String
    var name = ""
    var text: String
    /// Return is pressed after it, which sends the message in apps where Return sends. Optional, so a library an older
    /// version wrote is read as it is.
    var enter: Bool?
    /// The folder the person keeps it in, by its name; a folder is there as long as a snippet is in it.
    var folder: String?

    /// What a list or a tile calls it: its name, else its own first words.
    var title: String {
        if !name.isEmpty { return name }
        if let line = text.split(whereSeparator: \.isNewline).first(where: { !$0.allSatisfy(\.isWhitespace) }), !line.hasPrefix("{") { return String(line.prefix(40)) }
        let bare = keyword.drop { !$0.isLetter && !$0.isNumber }
        return bare.isEmpty ? keyword : bare.prefix(1).uppercased() + bare.dropFirst()
    }

    /// The text on one line, for a preview, without the mark for where the cursor goes.
    var preview: String {
        text.prefix(160).replacingOccurrences(of: "{cursor}", with: "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return true }
        return [keyword, name, text, folder ?? ""].contains { $0.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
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

    /// The folders in use, in the order of the person's alphabet.
    var folders: [String] { Set(all.compactMap(\.folder)).sorted { $0.localizedStandardCompare($1) == .orderedAscending } }

    /// Every snippet of a folder goes to another one, or to none.
    mutating func move(folder: String, to new: String?) {
        for i in snippets.indices where snippets[i].folder == folder { snippets[i].folder = new }
        for i in synced.indices where synced[i].folder == folder { synced[i].folder = new }
    }

    static var file: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent("library.json")
    }

    /// Nil when there is no file yet, or it cannot be read.
    static func load(from url: URL? = file) -> SharedLibrary? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SharedLibrary.self, from: data)
    }

    func save(to url: URL? = file) throws {
        guard let url else { throw CocoaError(.fileNoSuchFile) }
        try JSONEncoder().encode(self).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
