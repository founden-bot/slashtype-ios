import Foundation

/// The keywords Slashtype suggests, in letters the person's keyboard has: "/late" cannot be typed on Russian, Ukrainian,
/// Greek, Hebrew or Arabic letters.
enum Keywords {
    private static let latin = ["/addr", "/late", "/thanks", "/today", "/email", "/phone", "/pay", "/meet", "/sig", "/reply"]
    private static let own: [String: [String]] = [
        "ru": ["/адрес", "/опоздаю", "/спасибо", "/сегодня", "/почта", "/телефон", "/оплата", "/звонок", "/подпись", "/ответ"],
        "uk": ["/адреса", "/запізнюсь", "/дякую", "/сьогодні", "/пошта", "/телефон", "/оплата", "/дзвінок", "/підпис", "/відповідь"],
        "el": ["/διευ", "/αργω", "/ευχ", "/ημερ", "/μειλ", "/τηλ", "/πληρ", "/ραντ", "/υπογ", "/απαντ"],
        "he": ["/כתובת", "/איחור", "/תודה", "/היום", "/מייל", "/טלפון", "/תשלום", "/שיחה", "/חתימה", "/תשובה"],
        "ar": ["/عنوان", "/تأخير", "/شكرا", "/اليوم", "/بريد", "/هاتف", "/دفع", "/موعد", "/توقيع", "/رد"],
    ]

    static func own(_ keyword: String, in language: String = Alphabet.mine[0].language) -> String {
        latin.firstIndex(of: keyword).flatMap { own[language]?[$0] } ?? keyword
    }

    /// A keyword from the first word of a name or a text, in the plainest letters the keyboard has: "/lodz" for "Łódź".
    static func from(_ text: String, alphabets: [Alphabet] = Alphabet.mine) -> String {
        func first(_ s: String) -> String { s.split { !$0.isLetter && !$0.isNumber }.first.map(String.init) ?? "" }
        let mine = alphabets[0]
        var word = first(mine.isLatin ? spelled(text, in: mine.language) : mine.language == "el" ? text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil) : text.lowercased())
        if !alphabets.contains(where: { $0.types(word) }) { word = first(spelled(text, in: mine.language)) }
        word = alphabets.contains { $0.types(word) } ? String(word.prefix(12)) : ""
        return "/" + (word.count < 2 ? word + "text" : word)
    }

    /// In plain Latin letters: Japanese as it is read, everything else sign by sign.
    private static func spelled(_ text: String, in language: String) -> String {
        guard language == "ja" else { return text.applyingTransform(StringTransform("Any-Latin; Latin-ASCII; Any-Lower"), reverse: false) ?? text.lowercased() }
        let s = text as CFString
        let words = CFStringTokenizerCreate(nil, s, CFRange(location: 0, length: CFStringGetLength(s)), kCFStringTokenizerUnitWord, Locale(identifier: "ja") as CFLocale)
        var read = ""
        while read.count < 3, !CFStringTokenizerAdvanceToNextToken(words).isEmpty {
            read += CFStringTokenizerCopyCurrentTokenAttribute(words, kCFStringTokenizerAttributeLatinTranscription) as? String ?? ""
        }
        return read.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    }
}
