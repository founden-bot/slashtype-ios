import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A document holds only the three fields the sender reviewed. It is also
/// readable by the website's JSON importer. Never serialize SharedLibrary here.
struct ReplyFile: Transferable, Sendable {
    static let type = UTType(exportedAs: "co.slashtype.replies", conformingTo: .json)
    // One App Store Connect link for all recipients, including people who
    // have never installed the app. No user ID or file details go into it.
    static let storePage = "https://apps.apple.com/app/apple-store/id6850892977?pt=129133584&ct=SharedReplies&mt=8"
    static let byteLimit = 1_000_000
    static let rowLimit = 1_000

    enum Problem: Error { case invalid, tooLarge, occupied, limit }
    private struct Reply: Codable {
        let keyword: String
        let name: String
        let text: String
        init(_ s: Snippet) { keyword = s.keyword; name = s.name; text = s.text }
        var snippet: Snippet { Snippet(keyword: keyword, name: name, text: text) }
    }
    private struct Document: Codable {
        let format: String
        let version: Int
        let snippets: [Reply]
    }
    let bytes: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: type) { $0.bytes }
            .suggestedFileName("Slashtype.slashtype")
    }

    init(_ selection: [Snippet]) throws {
        try Self.validate(selection)
        let document = Document(format: Self.type.identifier, version: 1, snippets: selection.map(Reply.init))
        let encoded = try JSONEncoder().encode(document)
        guard encoded.count <= Self.byteLimit else { throw Problem.tooLarge }
        bytes = encoded
    }

    private static func validate(_ items: [Snippet]) throws {
        guard !items.isEmpty else { throw Problem.invalid }
        guard items.count <= rowLimit else { throw Problem.tooLarge }
        var seen = Set<String>()
        for s in items {
            guard s.keyword.count >= 2, s.keyword.utf16.count <= KeywordRule.maxLength,
                  !s.keyword.contains(where: \.isWhitespace), seen.insert(s.keyword).inserted,
                  !s.keyword.unicodeScalars.contains(where: { $0.properties.isBidiControl || CharacterSet.controlCharacters.contains($0) }),
                  !s.text.allSatisfy(\.isWhitespace), !s.text.contains("\0"), !s.name.contains("\0")
            else { throw Problem.invalid }
            guard s.name.utf16.count <= 200, s.text.utf16.count <= 100_000 else { throw Problem.tooLarge }
        }
    }

    static func decode(_ data: Data) throws -> [Snippet] {
        guard data.count <= byteLimit else { throw Problem.tooLarge }
        let decoder = JSONDecoder()
        let rows: [Reply]
        if let file = try? decoder.decode(Document.self, from: data) {
            guard file.format == type.identifier, file.version == 1 else { throw Problem.invalid }
            rows = file.snippets
        } else {
            // The Slashtype JSON download from the web editor is a bare array.
            rows = try decoder.decode([Reply].self, from: data)
        }
        let items = rows.map(\.snippet)
        try validate(items)
        return items
    }

    /// Keep a security-scoped grant only while reading the chosen file. Never
    /// retain a bookmark, make a second copy, or follow a network URL.
    static func read(_ url: URL) async throws -> [Snippet] {
        guard url.isFileURL, ["slashtype", "json"].contains(url.pathExtension.lowercased()) else { throw Problem.invalid }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        return try await Task.detached(priority: .userInitiated) {
            var failure: NSError?
            var result: Result<[Snippet], Error> = .failure(Problem.invalid)
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &failure) { file in
                result = Result {
                    guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { throw Problem.invalid }
                    let handle = try FileHandle(forReadingFrom: file)
                    defer { try? handle.close() }
                    // A URL can cache a previous size. Bound the bytes on the
                    // open descriptor, even when the file has been replaced.
                    var data = Data()
                    while let chunk = try handle.read(upToCount: byteLimit + 1 - data.count), !chunk.isEmpty {
                        data.append(chunk)
                        guard data.count <= byteLimit else { throw Problem.tooLarge }
                    }
                    return try decode(data)
                }
            }
            if let failure { throw failure }
            return try result.get()
        }.value
    }

    /// Recheck the latest on-device and connected keywords together immediately
    /// before the single atomic write, including after a purchase or restore.
    static func adding(_ selection: [Snippet], to original: SharedLibrary) throws -> SharedLibrary {
        try validate(selection)
        let occupied = Set(original.all.map(\.keyword))
        guard selection.allSatisfy({ !occupied.contains($0.keyword) }) else { throw Problem.occupied }
        guard original.unlimited || original.snippets.count + selection.count <= SharedLibrary.freeLimit else { throw Problem.limit }
        var updated = original
        updated.snippets.insert(contentsOf: selection.map { Reply($0).snippet }, at: 0)
        return updated
    }
}
