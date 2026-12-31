import Foundation

/// One unique fill-in blank in a reusable reply, such as "[name]" -> label "name".
struct BlankField: Equatable, Hashable, Identifiable {
    let raw: String
    let label: String
    var id: String { raw.lowercased() }

    /// Display title with first character capitalized for form labels.
    var title: String {
        guard let first = label.first else { return label }
        return first.uppercased() + label.dropFirst()
    }
}

/// One tappable token in a real reply when turning customer details into [blanks].
struct ReplyToken: Equatable, Identifiable {
    let id: Int
    let text: String
    let range: Range<String.Index>
    let isBlank: Bool
}

/// Pure rules for turning a real customer reply into a reusable [blank] template and filling it cleanly for one
/// customer at a time without mutating the saved snippet or persisting customer details.
enum BlankFill {
    enum Issue: Equatable {
        case empty(BlankField)
        case brackets(BlankField)

        var field: BlankField {
            switch self {
            case .empty(let f), .brackets(let f): return f
            }
        }
    }

    private static let disallowedLabelCharacters = CharacterSet(charactersIn: "[]\n\r\"`{}<>\\|=")

    /// Ordered unique [blank] fields in `text`, deduplicated case-insensitively so filling `[name]` once fills every
    /// occurrence of `[name]` in the reply.
    static func uniqueBlanks(in text: String, limit: Int = 12) -> [BlankField] {
        var seen = Set<String>()
        var out: [BlankField] = []
        for range in Placeholders.blanks(in: text) {
            let raw = String(text[range])
            let key = raw.lowercased()
            if !seen.insert(key).inserted { continue }
            let label = String(raw.dropFirst().dropLast())
            out.append(BlankField(raw: raw, label: label))
            if out.count >= limit { break }
        }
        return out
    }

    /// Normalizes a user-provided blank label so `[label]` is guaranteed to match `Placeholders.blanks(in:)`.
    static func cleanLabel(_ raw: String) -> String? {
        let stripped = raw.unicodeScalars.map { disallowedLabelCharacters.contains($0) ? " " : String($0) }.joined()
        let collapsed = stripped.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let capped = String(collapsed.prefix(60)).trimmingCharacters(in: .whitespaces)
        guard capped.count >= 2, capped != "sic" else { return nil }
        let probe = "x [\(capped)] y"
        let found = Placeholders.blanks(in: probe)
        guard found.count == 1, String(probe[found[0]]) == "[\(capped)]" else { return nil }
        return capped
    }

    /// Replaces literal occurrences of `detail` outside existing `[blank]` spans with `[label]`.
    static func replaceDetail(_ detail: String, withLabel rawLabel: String, in text: String) -> (text: String, count: Int, blank: String)? {
        let needle = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty, let label = cleanLabel(rawLabel) else { return nil }
        let blank = "[\(label)]"
        let existing = Placeholders.blanks(in: text)
        var out = ""
        var pos = text.startIndex
        var count = 0

        func replaceSegment(_ start: String.Index, _ end: String.Index) {
            guard start < end else { return }
            var cursor = start
            while cursor < end, let hit = text.range(of: needle, range: cursor ..< end) {
                out += text[cursor ..< hit.lowerBound]
                out += blank
                count += 1
                cursor = hit.upperBound
            }
            out += text[cursor ..< end]
        }

        for span in existing {
            replaceSegment(pos, span.lowerBound)
            out += text[span]
            pos = span.upperBound
        }
        replaceSegment(pos, text.endIndex)
        return count > 0 ? (out, count, blank) : nil
    }

    /// First blank whose value is empty/whitespace or contains literal `[` or `]`.
    static func firstIssue(in blanks: [BlankField], values: [String: String]) -> Issue? {
        for field in blanks {
            let value = (values[field.id] ?? values[field.raw] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if value.isEmpty { return .empty(field) }
            if value.contains("[") || value.contains("]") { return .brackets(field) }
        }
        return nil
    }

    /// Renders a customer reply from `templateText` and one-off `values` without modifying any saved snippet.
    /// Dynamic placeholders (`{date}`, `{time}`, `{cursor}`, ...) are expanded first; blank replacements are never
    /// re-parsed for placeholders so customer input is treated strictly as literal text.
    static func render(
        _ templateText: String,
        values: [String: String],
        now: Date = Date(),
        clipboard: String? = nil,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> Placeholders.Filled {
        let filled = Placeholders.fill(templateText, now: now, clipboard: clipboard, calendar: calendar, locale: locale)
        guard !filled.blanks.isEmpty else { return filled }

        let chars = Array(filled.text)
        let cursorIndex = filled.cursorBack > 0 ? max(0, chars.count - filled.cursorBack) : nil
        var out = ""
        var pos = 0
        var newCursorIndex: Int? = cursorIndex == 0 ? 0 : nil
        var remainingBlanks: [Range<Int>] = []

        func appendPlain(_ range: Range<Int>) {
            guard range.lowerBound < range.upperBound else { return }
            if let ci = cursorIndex, newCursorIndex == nil, ci >= range.lowerBound, ci <= range.upperBound {
                newCursorIndex = out.count + (ci - range.lowerBound)
            }
            out += String(chars[range])
        }

        for b in filled.blanks {
            appendPlain(pos ..< b.lowerBound)
            let raw = String(chars[b])
            let key = raw.lowercased()
            let replacement = (values[key] ?? values[raw] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let start = out.count
            if !replacement.isEmpty {
                out += replacement
            } else {
                out += raw
                remainingBlanks.append(start ..< out.count)
            }
            if let ci = cursorIndex, newCursorIndex == nil, ci >= b.lowerBound, ci <= b.upperBound {
                newCursorIndex = out.count
            }
            pos = b.upperBound
        }
        appendPlain(pos ..< chars.count)
        if let ci = cursorIndex, newCursorIndex == nil, ci >= chars.count {
            newCursorIndex = out.count
        }
        let back = newCursorIndex.map { max(0, out.count - $0) } ?? 0
        return Placeholders.Filled(text: out, cursorBack: back, blanks: remainingBlanks)
    }

    private static let edgePunctuation = CharacterSet(charactersIn: ",.!?;:()\"'“”‘’")

    /// Splits a reply into tappable tokens (keeping existing `[blanks]` intact) so a user on an iPhone can tap any
    /// customer detail ("Sarah", "#4821", "3:00" ..< "PM") and turn it into a blank.
    static func tokens(in text: String) -> [ReplyToken] {
        let existing = Placeholders.blanks(in: text)
        var out: [ReplyToken] = []
        var nextId = 0

        func scanPlain(_ start: String.Index, _ end: String.Index) {
            var i = start
            while i < end {
                while i < end, text[i].isWhitespace { i = text.index(after: i) }
                guard i < end else { break }
                var j = i
                while j < end, !text[j].isWhitespace { j = text.index(after: j) }
                // Trim outer sentence punctuation so tapping "Sarah," selects "Sarah", while keeping "#4821" and "3:00".
                var a = i, b = j
                while a < b, text[a].unicodeScalars.allSatisfy({ edgePunctuation.contains($0) }) { a = text.index(after: a) }
                while b > a {
                    let prev = text.index(before: b)
                    if text[prev].unicodeScalars.allSatisfy({ edgePunctuation.contains($0) }) { b = prev } else { break }
                }
                guard a < b else { i = j; continue }
                out.append(ReplyToken(id: nextId, text: String(text[a ..< b]), range: a ..< b, isBlank: false))
                nextId += 1
                i = j
            }
        }

        var pos = text.startIndex
        for span in existing {
            scanPlain(pos, span.lowerBound)
            out.append(ReplyToken(id: nextId, text: String(text[span]), range: span, isBlank: true))
            nextId += 1
            pos = span.upperBound
        }
        scanPlain(pos, text.endIndex)
        return out
    }

    /// Extracts the contiguous plain-text slice spanning two non-blank tokens (e.g. "3:00" and "PM" -> "3:00 PM").
    /// Returns nil if an existing `[blank]` sits between them.
    static func spanText(from a: ReplyToken, to b: ReplyToken, in text: String, tokens: [ReplyToken]) -> String? {
        guard !a.isBlank, !b.isBlank else { return nil }
        let low = min(a.id, b.id), high = max(a.id, b.id)
        let slice = tokens.filter { $0.id >= low && $0.id <= high }
        guard !slice.isEmpty, !slice.contains(where: \.isBlank) else { return nil }
        let start = slice.first!.range.lowerBound
        let end = slice.last!.range.upperBound
        guard start < end else { return nil }
        let result = String(text[start ..< end])
        return result.contains("\n") ? nil : result
    }
}

/// Volatile, in-memory-only state for filling a snippet's `[blanks]` inside the Slashtype keyboard.
/// Never persisted to UserDefaults or disk; discarded on commit, cancel, keyboard hide, or host field change.
struct BlankFillSession: Equatable {
    enum StepResult: Equatable {
        case moved
        case needs(BlankFill.Issue)
        case ready(Placeholders.Filled)
    }

    let snippet: Snippet
    let blanks: [BlankField]
    var index: Int = 0
    var values: [String: String] = [:]
    /// Exact typed keyword in host field (e.g. "/ready") to erase upon commit, or nil when picked from a tile/search.
    let typedKeyword: String?
    /// Trailing punctuation/space after a prefix-waiting keyword, if any.
    let trailing: String?
    /// Host field context when filling began, used to detect switching chats or fields mid-fill.
    let hostBefore: String
    let hostAfter: String
    var warning: String?

    var current: BlankField { blanks[min(max(0, index), blanks.count - 1)] }
    var isLast: Bool { index >= blanks.count - 1 }
    var currentValue: String {
        get { values[current.id] ?? "" }
        set { values[current.id] = newValue; warning = nil }
    }
    var canCommit: Bool { BlankFill.firstIssue(in: blanks, values: values) == nil }

    mutating func append(_ text: String) {
        currentValue += text
    }

    mutating func backspace(byWord: Bool) {
        warning = nil
        var text = currentValue
        guard !text.isEmpty else { return }
        if !byWord {
            text.removeLast()
        } else {
            let spaces = text.reversed().prefix { $0.isWhitespace }.count
            let word = text.dropLast(spaces).reversed().prefix { !$0.isWhitespace }.count
            text.removeLast(min(text.count, max(1, spaces + word)))
        }
        currentValue = text
    }

    mutating func replaceLast(_ typed: String, with other: String) {
        guard currentValue.hasSuffix(typed) else { return }
        var text = currentValue
        text.removeLast(typed.count)
        text += other
        currentValue = text
    }

    mutating func cycleField() {
        guard blanks.count > 1 else { return }
        index = (index + 1) % blanks.count
        warning = nil
    }

    /// True if the host app's text field changed while filling (e.g. user switched conversations or fields).
    func hostChanged(before: String, after: String) -> Bool {
        before != hostBefore || after != hostAfter
    }

    /// Advances to the next blank, or validates & renders the final message on the last blank.
    mutating func advanceOrCommit(now: Date = Date(), calendar: Calendar = .current, locale: Locale = .current) -> StepResult {
        if !isLast {
            index += 1
            warning = nil
            return .moved
        }
        if let issue = BlankFill.firstIssue(in: blanks, values: values) {
            if let badIndex = blanks.firstIndex(of: issue.field) { index = badIndex }
            switch issue {
            case .empty(let f): warning = String(localized: "Fill in \(f.label)")
            case .brackets: warning = String(localized: "Remove [ and ]")
            }
            return .needs(issue)
        }
        let text = snippet.text.contains("{cursor}") ? snippet.text : snippet.text.replacingOccurrences(of: "{clipboard}", with: "{cursor}")
        let filled = BlankFill.render(text, values: values, now: now, clipboard: "", calendar: calendar, locale: locale)
        return .ready(filled)
    }
}
