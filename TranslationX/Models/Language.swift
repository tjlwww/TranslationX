import Foundation
import NaturalLanguage

struct AppLanguage: Identifiable, Hashable {
    let id: String
    let name: String
    /// BCP-47 code used to pick a system voice. Nil for automatic detection.
    let speechCode: String?

    var phoneticName: String {
        switch id {
        case "zh-Hans", "zh-Hant":
            "拼音"
        case "ja", "ko":
            "罗马字"
        case "ru", "ar", "th":
            "转写"
        case "auto":
            "音标"
        default:
            "国际音标"
        }
    }

    static let auto = AppLanguage(id: "auto", name: "自动检测", speechCode: nil)
    static let simplifiedChinese = AppLanguage(id: "zh-Hans", name: "简体中文", speechCode: "zh-CN")
    static let traditionalChinese = AppLanguage(id: "zh-Hant", name: "繁体中文", speechCode: "zh-TW")
    static let english = AppLanguage(id: "en", name: "英语", speechCode: "en-US")

    static let catalog: [AppLanguage] = [
        auto,
        simplifiedChinese,
        traditionalChinese,
        english,
        AppLanguage(id: "ja", name: "日语", speechCode: "ja-JP"),
        AppLanguage(id: "ko", name: "韩语", speechCode: "ko-KR"),
        AppLanguage(id: "fr", name: "法语", speechCode: "fr-FR"),
        AppLanguage(id: "de", name: "德语", speechCode: "de-DE"),
        AppLanguage(id: "es", name: "西班牙语", speechCode: "es-ES"),
        AppLanguage(id: "pt", name: "葡萄牙语", speechCode: "pt-BR"),
        AppLanguage(id: "ru", name: "俄语", speechCode: "ru-RU"),
        AppLanguage(id: "ar", name: "阿拉伯语", speechCode: "ar-SA"),
        AppLanguage(id: "it", name: "意大利语", speechCode: "it-IT"),
        AppLanguage(id: "vi", name: "越南语", speechCode: "vi-VN"),
        AppLanguage(id: "th", name: "泰语", speechCode: "th-TH"),
        AppLanguage(id: "id", name: "印尼语", speechCode: "id-ID"),
    ]

    static var sources: [AppLanguage] { catalog }
    static var targets: [AppLanguage] { catalog.filter { $0.id != auto.id } }

    static func find(_ id: String) -> AppLanguage? {
        catalog.first { $0.id == id }
    }

    static func detect(in text: String) -> AppLanguage? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        guard let language = recognizer.dominantLanguage else { return nil }
        return find(language.rawValue)
    }
}
