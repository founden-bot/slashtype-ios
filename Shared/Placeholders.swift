import Foundation

/// The dynamic placeholders a snippet's text may hold, filled in at the moment it is typed. Pure: the clock, the
/// clipboard, the calendar and the locale come in as arguments, so the tests check every rule without typing anything.
///
/// The set is the one Raycast's and Alfred's snippets share, in their own spelling, so a snippet imported from either
/// types as it did there, and the website states the same list to the person writing a snippet
/// (slashtype.co, which also converts Espanso's and TextExpander's spellings on import):
///
///   {clipboard}                 what the clipboard held when the keyword was typed
///   {cursor}                    where the cursor stays once the text is in (the first one; any other is left out)
///   {date} {time} {datetime}    now, in this device's own date and time style
///   {day}                       today's weekday ("Wednesday")
///   {uuid}                      a new random identifier
///
/// Dates take a style or a pattern and an offset, in either app's spelling:
///   Raycast: {date format="yyyy-MM-dd"}, {date offset="+2y +5M"}, {day offset=-3d}, {datetime format="d MMM, HH:mm" offset="-2h"}
///            (manual.raycast.com/dynamic-placeholders, read 2 Dec 2026)
///   Alfred:  {date:short}, {date:long}, {time:full}, {date +7d +3h:long}
///            (alfredapp.com/help/workflows/advanced/placeholders, read 2 Dec 2026); a pattern after the colon also works
/// Offset units: m minutes, h hours, d days, w weeks, M months, y years. Patterns are Unicode's (the ones macOS uses).
///
/// Anything else between braces ({argument}, {selection}, {clipboard offset=1}, an Espanso {{name}}, plain prose in
/// braces) is not a placeholder Slashtype fills, so it types exactly as written. A name in double braces is Espanso's
/// variable, never one of these.
enum Placeholders {
    struct Filled: Equatable {
        /// The text to type.
        let text: String
        /// How many characters the cursor goes back from the end once the text is in (0: it stays at the end).
        let cursorBack: Int
    }

    private static let names = "clipboard|cursor|datetime|date|time|day|uuid"
    /// One placeholder: its name, then Alfred's offsets and `:style-or-pattern`, or Raycast's attributes.
    private static let token = try! NSRegularExpression(
        pattern: #"(?<!\{)\{(\#(names))((?:\s+[+-]\d+[mhdwMy])*)(?::([^{}\n]+))?((?:\s+[a-z]+=(?:"[^"\n]*"|[^\s"{}]+))*)\s*\}(?!\})"#)
    private static let attribute = try! NSRegularExpression(pattern: #"([a-z]+)=(?:"([^"\n]*)"|([^\s"{}]+))"#)
    private static let offsetTerm = try! NSRegularExpression(pattern: #"([+-])(\d+)([mhdwMy])"#)

    static func fill(_ text: String, now: Date = Date(), clipboard: String?, calendar: Calendar = .current, locale: Locale = .current) -> Filled {
        guard text.contains("{") else { return Filled(text: text, cursorBack: 0) }
        let range = NSRange(text.startIndex..., in: text)
        var out = ""
        var cursorAt: String.Index?
        var last = text.startIndex
        for match in token.matches(in: text, range: range) {
            guard let whole = Range(match.range, in: text),
                  let value = fill(match: match, in: text, now: now, clipboard: clipboard ?? "", calendar: calendar, locale: locale) else { continue }
            out += text[last..<whole.lowerBound]
            if value == cursorMark {
                if cursorAt == nil { cursorAt = out.endIndex }
            } else {
                out += value
            }
            last = whole.upperBound
        }
        out += text[last...]
        let back = cursorAt.map { out[$0...].count } ?? 0
        return Filled(text: out, cursorBack: back)
    }

    /// Stands for {cursor} while the text is put together (a value no other placeholder can produce).
    private static let cursorMark = "\u{0}cursor\u{0}"

    /// The value of one matched placeholder, or nil when it is not one Slashtype fills (it then types as written).
    private static func fill(match: NSTextCheckingResult, in text: String, now: Date, clipboard: String, calendar: Calendar, locale: Locale) -> String? {
        func group(_ i: Int) -> String? { Range(match.range(at: i), in: text).map { String(text[$0]) } }
        guard let name = group(1) else { return nil }
        let alfredOffsets = group(2) ?? ""
        let alfredFormat = group(3)?.trimmingCharacters(in: .whitespaces)
        var attributes: [String: String] = [:]
        if let raw = group(4), !raw.isEmpty {
            let r = NSRange(raw.startIndex..., in: raw)
            for a in attribute.matches(in: raw, range: r) {
                guard let key = Range(a.range(at: 1), in: raw).map({ String(raw[$0]) }) else { continue }
                let value = Range(a.range(at: 2), in: raw).map { String(raw[$0]) } ?? Range(a.range(at: 3), in: raw).map { String(raw[$0]) } ?? ""
                attributes[key] = value
            }
        }
        let isDate = ["date", "time", "datetime", "day"].contains(name)
        // Options only a date takes, or an attribute Slashtype does not know, mean another app's placeholder.
        if !isDate && (!alfredOffsets.isEmpty || alfredFormat != nil || !attributes.isEmpty) { return nil }
        if attributes.keys.contains(where: { $0 != "format" && $0 != "offset" }) { return nil }
        if alfredFormat != nil && attributes["format"] != nil { return nil }

        switch name {
        case "clipboard": return clipboard
        case "cursor": return cursorMark
        case "uuid": return UUID().uuidString  // in capitals, as Raycast types it
        default: break
        }
        guard let moment = shift(now, by: alfredOffsets + " " + (attributes["offset"] ?? ""), calendar: calendar) else { return nil }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        let styles: [String: DateFormatter.Style] = ["short": .short, "medium": .medium, "long": .long, "full": .full]
        if let pattern = attributes["format"] ?? alfredFormat.flatMap({ styles[$0] == nil ? $0 : nil }), !pattern.isEmpty {
            formatter.dateFormat = pattern
        } else if name == "day" {
            formatter.dateFormat = "EEEE"
        } else {
            let style = alfredFormat.flatMap { styles[$0] }
            formatter.dateStyle = name == "time" ? .none : (style ?? .medium)
            formatter.timeStyle = name == "date" ? .none : (style ?? .short)
        }
        return formatter.string(from: moment)
    }

    /// `date` moved by every term in `terms` ("+3d", "-2h", "+1M"); nil when a term cannot be applied.
    private static func shift(_ date: Date, by terms: String, calendar: Calendar) -> Date? {
        var result = date
        let range = NSRange(terms.startIndex..., in: terms)
        for term in offsetTerm.matches(in: terms, range: range) {
            guard let sign = Range(term.range(at: 1), in: terms).map({ terms[$0] }),
                  let amount = Range(term.range(at: 2), in: terms).flatMap({ Int(terms[$0]) }),
                  let unit = Range(term.range(at: 3), in: terms).map({ terms[$0] }) else { return nil }
            let value = sign == "-" ? -amount : amount
            let component: Calendar.Component
            switch unit {
            case "m": component = .minute
            case "h": component = .hour
            case "d": component = .day
            case "w": component = .weekOfYear
            case "M": component = .month
            default: component = .year
            }
            guard let moved = calendar.date(byAdding: component, value: value, to: result) else { return nil }
            result = moved
        }
        return result
    }
}
