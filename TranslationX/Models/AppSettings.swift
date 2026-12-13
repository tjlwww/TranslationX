import Foundation
import Observation

enum ProviderPreset: String, CaseIterable, Identifiable {
    case deepSeek
    case ollama
    case openAI
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ollama: "Ollama"
        case .deepSeek: "DeepSeek"
        case .openAI: "OpenAI"
        case .custom: "自定义"
        }
    }
}

@MainActor
@Observable
final class AppSettings {
    nonisolated static let ollamaURL = "http://127.0.0.1:11434/v1"
    nonisolated static let deepSeekURL = "https://api.deepseek.com"
    nonisolated static let openAIURL = "https://api.openai.com/v1"
    nonisolated static let ollamaDefaultModel = "qwen2.5"
    nonisolated static let deepSeekDefaultModel = "deepseek-flash"
    nonisolated static let openAIDefaultModel = "gpt-4o-mini"

    private enum Keys {
        static let baseURL = "baseURL"
        static let model = "model"
        static let preset = "preset"
        static let source = "sourceLanguageId"
        static let target = "targetLanguageId"
    }

    var baseURL: String
    var model: String
    var preset: ProviderPreset
    var sourceLanguageId: String
    var targetLanguageId: String
    var apiKey: String

    var sourceLanguage: AppLanguage {
        AppLanguage.find(sourceLanguageId) ?? .auto
    }

    var targetLanguage: AppLanguage {
        AppLanguage.find(targetLanguageId) ?? .simplifiedChinese
    }

    init() {
        let defaults = UserDefaults.standard
        let storedURL = defaults.string(forKey: Keys.baseURL) ?? Self.ollamaURL
        let storedModel = defaults.string(forKey: Keys.model) ?? Self.ollamaDefaultModel
        var storedSource = defaults.string(forKey: Keys.source) ?? AppLanguage.auto.id
        var storedTarget = defaults.string(forKey: Keys.target) ?? AppLanguage.simplifiedChinese.id
        if AppLanguage.find(storedSource) == nil {
            storedSource = AppLanguage.auto.id
        }
        if !AppLanguage.targets.contains(where: { $0.id == storedTarget }) {
            storedTarget = AppLanguage.simplifiedChinese.id
        }
        let storedPreset: ProviderPreset
        if let raw = defaults.string(forKey: Keys.preset), let preset = ProviderPreset(rawValue: raw) {
            storedPreset = preset
        } else {
            storedPreset = Self.inferredPreset(for: storedURL)
        }
        let storedKey = KeychainStore.load()

        baseURL = storedURL
        model = storedModel
        preset = storedPreset
        sourceLanguageId = storedSource
        targetLanguageId = storedTarget
        apiKey = storedKey
    }

    func setBaseURL(_ value: String) {
        baseURL = value
        let inferred = Self.inferredPreset(for: value)
        if inferred != preset {
            preset = inferred
        }
        persist()
    }

    func setModel(_ value: String) {
        model = value
        persist()
    }

    func setAPIKey(_ value: String) {
        apiKey = value
        persist()
    }

    func setSourceLanguage(_ id: String) {
        sourceLanguageId = id
        persist()
    }

    func setTargetLanguage(_ id: String) {
        targetLanguageId = id
        persist()
    }

    func applyPreset(_ newValue: ProviderPreset) {
        preset = newValue
        switch newValue {
        case .ollama:
            baseURL = Self.ollamaURL
            if model.isEmpty || model == Self.openAIDefaultModel || model == Self.deepSeekDefaultModel {
                model = Self.ollamaDefaultModel
            }
        case .deepSeek:
            baseURL = Self.deepSeekURL
            if model.isEmpty || model == Self.ollamaDefaultModel || model == Self.openAIDefaultModel {
                model = Self.deepSeekDefaultModel
            }
        case .openAI:
            baseURL = Self.openAIURL
            if model.isEmpty || model == Self.ollamaDefaultModel || model == Self.deepSeekDefaultModel {
                model = Self.openAIDefaultModel
            }
        case .custom:
            break
        }
        persist()
    }

    func persist() {
        let defaults = UserDefaults.standard
        defaults.set(baseURL, forKey: Keys.baseURL)
        defaults.set(model, forKey: Keys.model)
        defaults.set(preset.rawValue, forKey: Keys.preset)
        defaults.set(sourceLanguageId, forKey: Keys.source)
        defaults.set(targetLanguageId, forKey: Keys.target)
        KeychainStore.save(apiKey)
    }

    nonisolated static func inferredPreset(for url: String) -> ProviderPreset {
        switch canonical(url) {
        case ollamaURL: .ollama
        case deepSeekURL: .deepSeek
        case openAIURL: .openAI
        default: .custom
        }
    }

    nonisolated static func canonical(_ url: String) -> String {
        var value = url.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasSuffix("/") {
            value.removeLast()
        }
        return value
    }
}

enum KeychainStore {
    private static let service = "com.tjl.translationx"
    private static let account = "openai-compatible-api-key"

    static func load() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let string = String(data: data, encoding: .utf8) else {
            return ""
        }
        return string
    }

    static func save(_ value: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if value.isEmpty {
            SecItemDelete(query as CFDictionary)
            return
        }
        let data = Data(value.utf8)
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        if status == errSecSuccess {
            let attributes = [kSecValueData as String: data] as CFDictionary
            SecItemUpdate(query as CFDictionary, attributes)
        } else {
            var add = query
            add[kSecValueData as String] = data
            SecItemAdd(add as CFDictionary, nil)
        }
    }
}
