import Foundation

struct TranslationResult: Equatable {
    var text: String
    var sourcePhonetic: String?
    var targetPhonetic: String?
}

protocol TranslationProviding {
    func translate(text: String, from source: AppLanguage, to target: AppLanguage) async throws -> TranslationResult
}

enum TranslationError: LocalizedError, Equatable {
    case emptyModel
    case invalidURL
    case unauthorized
    case unreachable
    case server(String)
    case emptyResult
    case badResponse

    var errorDescription: String? {
        switch self {
        case .emptyModel:
            "请先在设置里填写模型名"
        case .invalidURL:
            "接口地址无效"
        case .unauthorized:
            "API Key 无效或未授权"
        case .unreachable:
            "无法连接到翻译接口"
        case .server(let message):
            "翻译接口返回错误：\(message)"
        case .emptyResult:
            "翻译结果为空"
        case .badResponse:
            "翻译接口返回了无法解析的内容"
        }
    }
}

struct OpenAICompatibleTranslator: TranslationProviding {
    var baseURL: String
    var model: String
    var apiKey: String

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 90
        configuration.timeoutIntervalForResource = 120
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    func translate(text: String, from source: AppLanguage, to target: AppLanguage) async throws -> TranslationResult {
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedModel.isEmpty else { throw TranslationError.emptyModel }

        let endpoint = try Self.endpoint(from: baseURL)
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }

        let body = ChatRequest(
            model: trimmedModel,
            temperature: 0.2,
            stream: false,
            messages: [
                ChatMessage(role: "system", content: Self.systemPrompt(from: source, to: target)),
                ChatMessage(role: "user", content: text),
            ]
        )
        request.httpBody = try JSONEncoder().encode(body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await Self.session.data(for: request)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw TranslationError.unreachable
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw TranslationError.unreachable
        }

        try Task.checkCancellation()

        guard let http = response as? HTTPURLResponse else {
            throw TranslationError.badResponse
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw TranslationError.unauthorized
        }
        if !(200 ... 299).contains(http.statusCode) {
            let message = Self.serverMessage(from: data) ?? "HTTP \(http.statusCode)"
            throw TranslationError.server(Self.clamp(message))
        }

        let decoded: ChatResponse
        do {
            decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        } catch {
            if let message = Self.serverMessage(from: data) {
                throw TranslationError.server(Self.clamp(message))
            }
            throw TranslationError.badResponse
        }

        let content = decoded.choices.first?.message.content?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !content.isEmpty else {
            if let message = Self.serverMessage(from: data) {
                throw TranslationError.server(Self.clamp(message))
            }
            throw TranslationError.emptyResult
        }
        let parsed = Self.parseResult(content)
        guard !parsed.text.isEmpty else { throw TranslationError.emptyResult }
        return parsed
    }

    static func parseResult(_ raw: String) -> TranslationResult {
        var lines = stripFences(raw).components(separatedBy: .newlines)
        if lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true {
            while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true {
                lines.removeLast()
            }
        }

        var translation: [String] = []
        var sourcePhonetic: String?
        var targetPhonetic: String?
        var mode = ResultSection.translation

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let value = markerValue("TEXT:", in: trimmed) {
                mode = .translation
                translation = value.isEmpty ? [] : [value]
                continue
            }
            if let value = markerValue("SRC:", in: trimmed) {
                mode = .source
                sourcePhonetic = value
                continue
            }
            if let value = markerValue("DST:", in: trimmed) {
                mode = .target
                targetPhonetic = value
                continue
            }
            switch mode {
            case .translation:
                translation.append(line)
            case .source:
                sourcePhonetic = appendLine(sourcePhonetic, line)
            case .target:
                targetPhonetic = appendLine(targetPhonetic, line)
            }
        }

        let text = translation.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard sourcePhonetic != nil || targetPhonetic != nil else {
            return TranslationResult(text: raw.trimmingCharacters(in: .whitespacesAndNewlines), sourcePhonetic: nil, targetPhonetic: nil)
        }
        return TranslationResult(
            text: text,
            sourcePhonetic: nonempty(sourcePhonetic),
            targetPhonetic: nonempty(targetPhonetic)
        )
    }

    static func endpoint(from baseURL: String) throws -> URL {
        var value = AppSettings.canonical(baseURL)
        guard !value.isEmpty else { throw TranslationError.invalidURL }
        if !value.hasSuffix("/chat/completions") {
            value += "/chat/completions"
        }
        guard let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else {
            throw TranslationError.invalidURL
        }
        return url
    }

    private static func systemPrompt(from source: AppLanguage, to target: AppLanguage) -> String {
        let targetDescription = "\(target.name) (\(target.id))"
        let direction: String
        if source.id == AppLanguage.auto.id {
            direction = "Detect the language of the user's message and translate it into \(targetDescription)."
        } else {
            direction = "Translate the user's message from \(source.name) (\(source.id)) into \(targetDescription)."
        }
        return """
        You are a translation engine. \(direction)
        Preserve line breaks and formatting. Do not explain or add quotation marks.
        Write the translation first.
        After the translation, output exactly two extra lines and nothing else:
        SRC: \(phoneticInstruction(for: source))
        DST: \(phoneticInstruction(for: target))
        """
    }

    private static func phoneticInstruction(for language: AppLanguage) -> String {
        switch language.id {
        case "zh-Hans":
            "Hanyu Pinyin with tone marks for the corresponding text. No slashes."
        case "zh-Hant":
            "Zhuyin (Bopomofo) for the corresponding text. No slashes."
        case "ja":
            "Hepburn romaji for the corresponding text. No slashes."
        case "ko":
            "Revised Romanization for the corresponding text. No slashes."
        case "auto":
            "the phonetic transcription of the original text: Pinyin with tone marks for Chinese, Hepburn romaji for Japanese, Revised Romanization for Korean, and IPA wrapped in slashes for every other language."
        default:
            "IPA wrapped in slashes for the corresponding text."
        }
    }

    private enum ResultSection {
        case translation
        case source
        case target
    }

    private static func stripFences(_ raw: String) -> String {
        var lines = raw.components(separatedBy: .newlines)
        if lines.first?.trimmingCharacters(in: .whitespaces).hasPrefix("```") == true {
            lines.removeFirst()
        }
        if lines.last?.trimmingCharacters(in: .whitespaces).hasPrefix("```") == true {
            lines.removeLast()
        }
        return lines.joined(separator: "\n")
    }

    private static func markerValue(_ marker: String, in line: String) -> String? {
        guard line.uppercased().hasPrefix(marker) else { return nil }
        return String(line.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
    }

    private static func appendLine(_ current: String?, _ line: String) -> String {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return current ?? "" }
        if let current, !current.isEmpty {
            return current + " " + trimmed
        }
        return trimmed
    }

    private static func nonempty(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func serverMessage(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let error = json["error"] as? String {
            return error
        }
        if let error = json["error"] as? [String: Any], let message = error["message"] as? String, !message.isEmpty {
            return message
        }
        if let message = json["message"] as? String, !message.isEmpty {
            return message
        }
        return nil
    }

    private static func clamp(_ message: String) -> String {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 180 { return trimmed }
        return String(trimmed.prefix(180)) + "…"
    }
}

private struct ChatRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let content: String
    }

    let model: String
    let temperature: Double
    let stream: Bool
    let messages: [Message]

    init(model: String, temperature: Double, stream: Bool, messages: [ChatMessage]) {
        self.model = model
        self.temperature = temperature
        self.stream = stream
        self.messages = messages.map { Message(role: $0.role, content: $0.content) }
    }
}

private struct ChatMessage {
    let role: String
    let content: String
}

private struct ChatResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: String?
        }

        let message: Message
    }

    let choices: [Choice]
}
