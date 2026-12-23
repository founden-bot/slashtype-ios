import Foundation

/// The letters of a language in the order people there know from the iPhone's own keyboard: three rows, and the letters
/// under a key that is held. Languages written with an input method (Japanese, Korean, Chinese) and Thai, whose letters
/// need more keys than there is room for, have the Latin letters here.
struct Alphabet: Equatable {
    var language: String
    let rows: [String]
    /// What the key says that shows these letters.
    var sign = "ABC"
    /// Hebrew and Arabic have no capital letters, so no Shift.
    var capitals = true
    var held: [String: String] = [:]

    var isLatin: Bool { sign == "ABC" }

    func upper(_ letter: String) -> String { capitals ? letter.uppercased(with: Locale(identifier: language == "tr" ? "tr" : "en")) : letter }

    /// The letters under this one: the language's own first.
    func under(_ letter: String) -> String {
        let own = held[letter] ?? "", all = Self.everywhere[letter] ?? ""
        return own + all.filter { !own.contains($0) && !rows.joined().contains($0) }
    }

    /// Whether a word can be typed with these letters.
    func types(_ word: String) -> Bool {
        let letters = Set(rows.joined()).union(rows.joined().flatMap { under(String($0)) })
        return word.lowercased().allSatisfy { !$0.isLetter || letters.contains($0) }
    }

    /// The letters this person's keyboard has: their own, and Latin ones behind a key where their own are others.
    static let mine = of(first: Locale.preferredLanguages.first ?? "en", shown: Bundle.main.preferredLocalizations.first ?? "en")

    static func of(first: String, shown: String) -> [Alphabet] {
        let a = of(first), b = of(shown)
        if !a.isLatin { return [a, of("en")] }
        return b.isLatin ? [a] : [b, a]
    }

    static func of(_ language: String) -> Alphabet {
        let code = language.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? "en"
        func latin(_ rows: [String], _ held: [String: String] = [:]) -> Alphabet { Alphabet(language: code, rows: rows, held: held) }
        switch code {
        case "de": return latin(["qwertzuiopü", "asdfghjklöä", "yxcvbnm"])
        case "cs", "sk", "sl", "hr": return latin(["qwertzuiop", "asdfghjkl", "yxcvbnm"], ["a": "á", "e": "éě", "i": "í", "o": "ó", "u": "úů", "y": "ý", "c": "čć", "s": "š", "z": "ž"])
        case "hu": return latin(["qwertzuiop", "asdfghjkl", "yxcvbnm"], ["a": "á", "e": "é", "i": "í", "o": "óöő", "u": "úüű"])
        case "es": return latin(["qwertyuiop", "asdfghjklñ", "zxcvbnm"])
        case "sv", "fi": return latin(["qwertyuiopå", "asdfghjklöä", "zxcvbnm"])
        case "da": return latin(["qwertyuiopå", "asdfghjklæø", "zxcvbnm"])
        case "nb", "nn", "no": return latin(["qwertyuiopå", "asdfghjkløæ", "zxcvbnm"])
        case "fr": return latin(["azertyuiop", "qsdfghjklm", "wxcvbn"])
        case "tr": return latin(["qwertyuıopğü", "asdfghjklşi", "zxcvbnmöç"])
        case "pl": return latin(["qwertyuiop", "asdfghjkl", "zxcvbnm"], ["a": "ą", "c": "ć", "e": "ę", "l": "ł", "n": "ń", "o": "ó", "s": "ś", "z": "żź"])
        case "pt": return latin(["qwertyuiop", "asdfghjkl", "zxcvbnm"], ["a": "ãáâà", "c": "ç", "e": "éê", "i": "í", "o": "õóô", "u": "ú"])
        case "ro": return latin(["qwertyuiop", "asdfghjkl", "zxcvbnm"], ["a": "ăâ", "i": "î", "s": "ș", "t": "ț"])
        case "vi": return latin(["qwertyuiop", "asdfghjkl", "zxcvbnm"], ["a": "áàảãạăâ", "d": "đ", "e": "éèẻẽẹê", "i": "íìỉĩị", "o": "óòỏõọôơ", "u": "úùủũụư", "y": "ýỳỷỹỵ"])
        case "ru": return Alphabet(language: code, rows: ["йцукенгшщзх", "фывапролджэ", "ячсмитьбю"], sign: "АБВ", held: ["е": "ё", "ь": "ъ"])
        case "uk": return Alphabet(language: code, rows: ["йцукенгшщзхї", "фівапролджє", "ячсмитьбю"], sign: "АБВ", held: ["г": "ґ", "ь": "’"])
        case "el": return Alphabet(language: code, rows: ["ςερτυθιοπ", "ασδφγηξκλ", "ζχψωβνμ"], sign: "ΑΒΓ", held: ["α": "ά", "ε": "έ", "η": "ή", "ι": "ίϊΐ", "ο": "ό", "υ": "ύϋΰ", "ω": "ώ"])
        case "he": return Alphabet(language: code, rows: ["קראטוןםפ", "שדגכעיחלךף", "זסבהנמצתץ"], sign: "אבג", capitals: false, held: ["ג": "׳", "ז": "׳", "צ": "׳", "ו": "״"])
        case "ar": return Alphabet(language: code, rows: ["ضصثقفغعهخحجد", "شسيبلاتنمكط", "ئءؤرىةوزظ"], sign: "أبج", capitals: false, held: ["ا": "أإآ", "د": "ذ", "ه": "ة", "ي": "ىئ", "و": "ؤ"])
        default: return latin(["qwertyuiop", "asdfghjkl", "zxcvbnm"])
        }
    }

    /// The same under every Latin letter and sign, whatever the language.
    private static let everywhere: [String: String] = [
        "a": "àáâäãåæą", "c": "çćč", "d": "ďđ", "e": "éèêëęě", "g": "ğ", "i": "íìîïı", "l": "łľ", "n": "ñńň", "o": "óòôöõøœő",
        "r": "ř", "s": "ßśšş", "t": "ťþ", "u": "úùûüůű", "y": "ýÿ", "z": "žźż", "?": "¿", "!": "¡", "'": "’‘“”„«»", "-": "–•", "$": "€£¥",
    ]
}
