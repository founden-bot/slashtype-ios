import Foundation

/// Ready wishes for a time of year (New Year, Lunar New Year, Ramadan, Eid): offered in the languages that have them, from a while
/// before the day until a while after it, since most people answer more wishes than they send. Resources/Occasions.json
/// holds the words and the days; nothing is fetched.
struct Occasion: Decodable, Identifiable {
    let id: String, symbol: String
    /// First and last day of each time it is offered: "2027-01-23", or "12-18" for one that comes on the same days every year.
    let when: [[String]]
    let words: [String: ReadyAnswers]

    static let all: [Occasion] = Bundle.main.url(forResource: "Occasions", withExtension: "json")
        .flatMap { try? JSONDecoder().decode([Occasion].self, from: Data(contentsOf: $0)) } ?? []

    struct Offer { let occasion: Occasion, ready: ReadyAnswers, key: String }

    /// What this day has for a person reading the app in this language.
    static func on(_ day: Date, in language: String, of all: [Occasion] = all) -> Offer? {
        let date = written(day)
        for o in all {
            guard let ready = o.words[language], o.when.contains(where: { $0.count == 2 && $0[0] <= date.suffix($0[0].count) && date.suffix($0[1].count) <= $0[1] }) else { continue }
            // December's wishes are for the year to come, so each year's are offered once.
            return Offer(occasion: o, ready: ready, key: "wishes-\(o.id)-\(written(day.addingTimeInterval(30 * 86400)).prefix(4))")
        }
        return nil
    }

    /// Today's, until the person has added them. "today" is a day of its own for the tests and the pictures.
    static func now(evenIfAdded: Bool = false) -> Offer? {
        let d = UserDefaults.standard
        let day = d.string(forKey: "today").flatMap { try? Date($0 + "T12:00:00Z", strategy: .iso8601) } ?? .now
        guard let offer = Bundle.main.preferredLocalizations.first.flatMap({ on(day, in: $0) }), evenIfAdded || !d.bool(forKey: offer.key) else { return nil }
        return offer
    }

    /// In the calendar the days above are written in, whichever one the phone shows.
    private static func written(_ day: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", locale: Locale(identifier: "en_US_POSIX"), c.year!, c.month!, c.day!)
    }
}
