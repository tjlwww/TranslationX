import Foundation

struct PhoneticLine: Equatable {
    var label: String
    var text: String
}

enum Phonetics {
    static func display(text: String, language: AppLanguage, model: String?) -> PhoneticLine? {
        let provided = model?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !provided.isEmpty {
            let resolved = resolvedLanguage(language, text: text)
            return PhoneticLine(label: label(for: provided, language: resolved), text: provided)
        }
        return local(text: text, language: language)
    }

    static func local(text: String, language: AppLanguage) -> PhoneticLine? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let resolved = resolvedLanguage(language, text: trimmed)
        guard let rule = transformRule(for: resolved.id) else { return nil }
        let transcribed = apply(rule, to: trimmed)
        guard !transcribed.isEmpty, transcribed.caseInsensitiveCompare(trimmed) != .orderedSame else { return nil }
        return PhoneticLine(label: resolved.phoneticName, text: transcribed)
    }

    private static func resolvedLanguage(_ language: AppLanguage, text: String) -> AppLanguage {
        if language.id == AppLanguage.auto.id {
            return AppLanguage.detect(in: text) ?? language
        }
        return language
    }

    private static func transformRule(for languageID: String) -> String? {
        switch languageID {
        case "zh-Hans", "zh-Hant":
            "Any-Latin"
        case "ja":
            "Any-Latin"
        case "ko":
            "Hangul-Latin"
        case "ru":
            "Cyrillic-Latin"
        case "ar":
            "Arabic-Latin"
        case "th":
            "Thai-Latin"
        default:
            nil
        }
    }

    static func label(for phonetic: String, language: AppLanguage) -> String {
        let scalars = phonetic.unicodeScalars
        if scalars.contains(where: { (0x3100 ... 0x312F).contains($0.value) }) {
            return "注音"
        }
        if phonetic.contains("/") {
            return "国际音标"
        }
        return language.phoneticName
    }

    private static func apply(_ rule: String, to text: String) -> String {
        let mutable = NSMutableString(string: text)
        guard CFStringTransform(mutable, nil, rule as CFString, false) else { return "" }
        return (mutable as String)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
