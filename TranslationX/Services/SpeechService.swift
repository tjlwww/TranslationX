import AVFoundation
import Observation

enum SpeechSide: Hashable {
    case source
    case output
}

enum VoicePicker {
    static func best(for speechCode: String) -> AVSpeechSynthesisVoice? {
        let code = normalize(speechCode)
        let matches = candidates(for: code)
        return matches.max { lhs, rhs in
            isBetter(rhs, than: lhs, code: code)
        }
    }

    private static func candidates(for code: String) -> [AVSpeechSynthesisVoice] {
        let voices = AVSpeechSynthesisVoice.speechVoices()
        let exact = voices.filter { normalize($0.language) == code }
        if !exact.isEmpty { return exact }

        if code == "zh-cn" || code == "zh-hans" {
            return voices.filter { ["zh-cn", "zh-hans"].contains(normalize($0.language)) }
        }
        if code == "zh-tw" || code == "zh-hant" || code == "zh-hk" {
            return voices.filter {
                ["zh-tw", "zh-hk", "zh-hant"].contains(normalize($0.language))
            }
        }

        let primary = code.split(separator: "-").first.map(String.init) ?? code
        return voices.filter { languagePrimary($0.language) == primary }
    }

    private static func isBetter(
        _ lhs: AVSpeechSynthesisVoice,
        than rhs: AVSpeechSynthesisVoice,
        code: String
    ) -> Bool {
        let leftQuality = qualityRank(lhs.quality)
        let rightQuality = qualityRank(rhs.quality)
        if leftQuality != rightQuality { return leftQuality > rightQuality }
        let leftExact = normalize(lhs.language) == code
        let rightExact = normalize(rhs.language) == code
        if leftExact != rightExact { return leftExact }
        return false
    }

    private static func qualityRank(_ quality: AVSpeechSynthesisVoiceQuality) -> Int {
        switch quality {
        case .premium: 3
        case .enhanced: 2
        case .default: 1
        @unknown default: 0
        }
    }

    private static func languagePrimary(_ language: String) -> String {
        normalize(language).split(separator: "-").first.map(String.init) ?? normalize(language)
    }

    private static func normalize(_ language: String) -> String {
        language.replacingOccurrences(of: "_", with: "-").lowercased()
    }
}

@MainActor
@Observable
final class SpeechService: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var generation = 0
    private var tokens: [ObjectIdentifier: Int] = [:]

    private(set) var activeSide: SpeechSide?
    private(set) var noticeSide: SpeechSide?
    private(set) var notice: String?

    static let missingVoiceNotice = "系统未安装该语言语音，已改用默认语音。可在「系统设置 → 辅助功能 → 朗读内容」中下载。"
    static let undetectedLanguageNotice = "未能识别语言，已改用默认语音。可在「系统设置 → 辅助功能 → 朗读内容」中下载。"
    static let noVoiceNotice = "系统没有可用的朗读语音。"

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func toggle(text: String, language: AppLanguage, side: SpeechSide) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if activeSide == side {
            stop()
            return
        }
        stop()

        guard let voice = voice(for: trimmed, language: language, side: side) else { return }

        let utterance = AVSpeechUtterance(string: trimmed)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        generation += 1
        tokens[ObjectIdentifier(utterance)] = generation
        activeSide = side
        synthesizer.speak(utterance)
    }

    func stop() {
        generation += 1
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        activeSide = nil
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let token = ObjectIdentifier(utterance)
        Task { @MainActor in
            self.finish(token)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let token = ObjectIdentifier(utterance)
        Task { @MainActor in
            self.finish(token)
        }
    }

    private func finish(_ token: ObjectIdentifier) {
        let stored = tokens.removeValue(forKey: token)
        guard stored == generation else { return }
        activeSide = nil
    }

    private func voice(for text: String, language: AppLanguage, side: SpeechSide) -> AVSpeechSynthesisVoice? {
        if language.id == AppLanguage.auto.id {
            guard let detected = AppLanguage.detect(in: text) else {
                noticeSide = side
                notice = Self.undetectedLanguageNotice
                return defaultVoice(side: side)
            }
            return matchedVoice(speechCode: detected.speechCode, side: side)
        }
        return matchedVoice(speechCode: language.speechCode, side: side)
    }

    private func matchedVoice(speechCode: String?, side: SpeechSide) -> AVSpeechSynthesisVoice? {
        if let speechCode, let voice = VoicePicker.best(for: speechCode) {
            notice = nil
            noticeSide = nil
            return voice
        }
        noticeSide = side
        notice = Self.missingVoiceNotice
        return defaultVoice(side: side)
    }

    private func defaultVoice(side: SpeechSide) -> AVSpeechSynthesisVoice? {
        let code = AVSpeechSynthesisVoice.currentLanguageCode()
        if let voice = AVSpeechSynthesisVoice(language: code) ?? AVSpeechSynthesisVoice.speechVoices().first {
            return voice
        }
        noticeSide = side
        notice = Self.noVoiceNotice
        return nil
    }
}
