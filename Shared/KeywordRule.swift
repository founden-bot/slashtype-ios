import Foundation

/// When a typed keyword becomes its snippet: the same rules as Slashtype for Mac, stated over the text before the cursor.
///   - A keyword expands the moment its last character is typed, when it starts the text or follows a space or
///     punctuation, never inside a word or a path ("src/fix", "http://x.com/cc"). Where words have no spaces between
///     them (Chinese, Japanese, Thai) it may follow a letter.
///   - A keyword that starts a longer one ("/mo" and "/monitor") waits for a space, Return or punctuation.
enum KeywordRule {
    static let maxLength = 64

    struct Match: Equatable {
        let keyword: String
        /// Characters to delete before the snippet goes in (the character just typed has not been inserted).
        let erase: Int
        /// Whether the character just typed goes in after the snippet.
        let replay: Bool
    }

    static func match(typing character: Character, after before: String, keywords: Set<String>) -> Match? {
        let whole = String(before.suffix(maxLength + 1)) + String(character)
        if let k = longest(endingIn: whole, keywords), !startsLonger(k, keywords) {
            return Match(keyword: k, erase: k.count - 1, replay: false)
        }
        if ends(character), let k = longest(endingIn: before, keywords), startsLonger(k, keywords) {
            return Match(keyword: k, erase: k.count, replay: true)
        }
        return nil
    }

    private static func startsLonger(_ keyword: String, _ all: Set<String>) -> Bool {
        all.contains { $0.count > keyword.count && $0.hasPrefix(keyword) }
    }

    private static func longest(endingIn text: String, _ keywords: Set<String>) -> String? {
        keywords.filter { k in
            guard !k.isEmpty, text.hasSuffix(k) else { return false }
            guard let previous = text.dropLast(k.count).last else { return true }
            return startsAfter(previous) || spaceless(previous) && k.first?.isLetter == false
        }.max { $0.count < $1.count }
    }

    /// The word being typed at the end of `before`, with the "/" it may start with: what the keyboard offers matches for.
    static func word(endingIn before: String) -> String {
        let run = String(before.reversed().prefix { !$0.isWhitespace }.reversed().suffix(maxLength))
        guard let slash = run.lastIndex(of: "/"), slash > run.startIndex, spaceless(run[run.index(before: slash)]) else { return run }
        return String(run[slash...])
    }

    /// Chinese, Japanese and Thai are written without spaces, so there a "/keyword" may follow a letter.
    static func spaceless(_ c: Character) -> Bool {
        guard let v = c.unicodeScalars.first?.value else { return false }
        return 0x0E00 ... 0x0E7F ~= v || 0x3040 ... 0x30FF ~= v || 0x3400 ... 0x9FFF ~= v || 0xF900 ... 0xFAFF ~= v
    }

    /// The snippets the word being typed could mean: its keyword or a word of its name starts with it.
    static func offers(for word: String, in snippets: [Snippet]) -> [Snippet] {
        let bare = word.drop { !$0.isLetter && !$0.isNumber }
        guard !word.isEmpty, !bare.isEmpty || word == "/" else { return [] }
        if bare.isEmpty { return snippets.filter { $0.keyword.hasPrefix(word) } }
        guard bare.count >= 2 || word.count > bare.count else { return [] }
        func begins(_ s: Substring) -> Bool { s.range(of: bare, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil }
        let byKeyword = snippets.filter { begins($0.keyword.drop { !$0.isLetter && !$0.isNumber }) }
        let byName = snippets.filter { s in !byKeyword.contains(s) && s.name.split(separator: " ").contains(where: begins) }
        return byKeyword + byName
    }

    private static let joiners: Set<Character> = ["/", "\\", ".", ":", "_", "-", "~", "@", "$", "%", "#", "&", "=", "+"]

    static func startsAfter(_ previous: Character) -> Bool {
        if previous.isWhitespace { return true }
        if previous.isLetter || previous.isNumber { return false }
        return !joiners.contains(previous)
    }

    static func ends(_ character: Character) -> Bool {
        if character.isWhitespace { return true }
        if character.isLetter || character.isNumber { return false }
        return !["_", "-", "/"].contains(character)
    }
}
