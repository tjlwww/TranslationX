import AppKit
import SwiftUI

@MainActor
@Observable
final class TranslatorSession {
    var input = ""
    var output = ""
    var errorMessage: String?
    var isTranslating = false
    var detectedLanguageId: String?
    var sourcePhonetic: String?
    var targetPhonetic: String?

    @ObservationIgnored private var requestID = UUID()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var debounce: Task<Void, Never>?

    var detectedLanguageName: String? {
        guard let detectedLanguageId else { return nil }
        return AppLanguage.find(detectedLanguageId)?.name
    }

    func refreshDetection() {
        detectedLanguageId = AppLanguage.detect(in: input)?.id
    }

    func schedule(using settings: AppSettings) {
        refreshDetection()
        debounce?.cancel()
        debounce = Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            begin(using: settings)
        }
    }

    func translateNow(using settings: AppSettings) {
        refreshDetection()
        debounce?.cancel()
        debounce = nil
        begin(using: settings)
    }

    func clear() {
        input = ""
        output = ""
        errorMessage = nil
        detectedLanguageId = nil
        sourcePhonetic = nil
        targetPhonetic = nil
        isTranslating = false
        debounce?.cancel()
        debounce = nil
        task?.cancel()
        requestID = UUID()
    }

    func swap(settings: AppSettings) {
        let source = settings.sourceLanguage
        let target = settings.targetLanguage
        if source.id == AppLanguage.auto.id {
            let detected = AppLanguage.find(detectedLanguageId ?? "") ?? AppLanguage.detect(in: input)
            settings.setSourceLanguage(target.id)
            if let detected, detected.id != AppLanguage.auto.id, detected.id != target.id {
                settings.setTargetLanguage(detected.id)
            } else {
                settings.setTargetLanguage(
                    target.id == AppLanguage.english.id
                        ? AppLanguage.simplifiedChinese.id
                        : AppLanguage.english.id
                )
            }
        } else {
            settings.setSourceLanguage(target.id)
            settings.setTargetLanguage(source.id)
        }
    }

    private func begin(using settings: AppSettings) {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        task?.cancel()
        guard !text.isEmpty else {
            output = ""
            errorMessage = nil
            isTranslating = false
            requestID = UUID()
            return
        }

        let id = UUID()
        requestID = id
        let translator = OpenAICompatibleTranslator(
            baseURL: settings.baseURL,
            model: settings.model,
            apiKey: settings.apiKey
        )
        let source = settings.sourceLanguage
        let target = settings.targetLanguage
        isTranslating = true
        errorMessage = nil
        sourcePhonetic = nil
        targetPhonetic = nil

        task = Task {
            do {
                let result = try await translator.translate(text: text, from: source, to: target)
                guard !Task.isCancelled, requestID == id else { return }
                output = result.text
                sourcePhonetic = result.sourcePhonetic
                targetPhonetic = result.targetPhonetic
                errorMessage = nil
                isTranslating = false
            } catch is CancellationError {
                return
            } catch let error as URLError where error.code == .cancelled {
                return
            } catch {
                guard !Task.isCancelled, requestID == id else { return }
                if let description = (error as? LocalizedError)?.errorDescription {
                    errorMessage = description
                } else {
                    errorMessage = error.localizedDescription
                }
                isTranslating = false
            }
        }
    }
}

struct TranslatorPanel: View {
    var settings: AppSettings
    @Bindable var session: TranslatorSession
    var speech: SpeechService

    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            topBar
            textCard(
                title: sourceTitle,
                phonetic: sourcePhoneticLine,
                notice: speech.noticeSide == .source ? speech.notice : nil
            ) {
                ZStack(alignment: .topLeading) {
                    InputTextView(text: session.input) { session.input = $0 }
                    if session.input.isEmpty {
                        Text("输入要翻译的内容")
                            .font(.system(size: 14))
                            .foregroundStyle(PanelColor.muted.opacity(0.7))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }
                }
            } actions: {
                iconButton("xmark", help: "清空", disabled: session.input.isEmpty) {
                    session.clear()
                    speech.stop()
                }
                speakButton(side: .source, text: session.input, language: settings.sourceLanguage, help: "朗读原文")
            }

            textCard(
                title: "译文",
                phonetic: targetPhoneticLine,
                notice: speech.noticeSide == .output ? speech.notice : nil
            ) {
                ZStack(alignment: .topLeading) {
                    ScrollView {
                        Text(session.output.isEmpty ? " " : session.output)
                            .font(.system(size: 14))
                            .foregroundStyle(session.output.isEmpty ? Color.clear : PanelColor.foreground)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                    }
                    if session.output.isEmpty && session.errorMessage == nil {
                        Text("译文会显示在这里")
                            .font(.system(size: 14))
                            .foregroundStyle(PanelColor.muted.opacity(0.7))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }
                    if session.output.isEmpty, let errorMessage = session.errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 13))
                            .foregroundStyle(PanelColor.destructive)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .padding(8)
                    }
                }
            } actions: {
                iconButton(copied ? "checkmark" : "doc.on.doc", help: copied ? "已复制" : "复制译文", disabled: session.output.isEmpty) {
                    copyOutput()
                }
                speakButton(side: .output, text: session.output, language: settings.targetLanguage, help: "朗读译文")
            }

            if !session.output.isEmpty, let errorMessage = session.errorMessage {
                Text(errorMessage)
                    .font(.system(size: 12))
                    .foregroundStyle(PanelColor.destructive)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }

            footer
        }
        .padding(16)
        .frame(width: 420, height: 560)
        .background(PanelColor.background)
        .onAppear {
            session.refreshDetection()
        }
        .onDisappear {
            speech.stop()
        }
        .onChange(of: session.input) { _, _ in
            session.schedule(using: settings)
        }
        .onChange(of: settings.sourceLanguageId) { _, _ in
            session.schedule(using: settings)
        }
        .onChange(of: settings.targetLanguageId) { _, _ in
            session.schedule(using: settings)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            speech.stop()
        }
    }

    private var sourceLanguageForPhonetic: AppLanguage {
        if settings.sourceLanguageId == AppLanguage.auto.id {
            return AppLanguage.find(session.detectedLanguageId ?? "") ?? .auto
        }
        return settings.sourceLanguage
    }

    private var sourcePhoneticLine: PhoneticLine? {
        Phonetics.display(
            text: session.input,
            language: sourceLanguageForPhonetic,
            model: session.sourcePhonetic
        )
    }

    private var targetPhoneticLine: PhoneticLine? {
        Phonetics.display(
            text: session.output,
            language: settings.targetLanguage,
            model: session.targetPhonetic
        )
    }

    private var sourceTitle: String {
        if settings.sourceLanguageId == AppLanguage.auto.id, let name = session.detectedLanguageName {
            return "原文 · \(name)"
        }
        return "原文"
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Picker("源语言", selection: Binding(
                get: { settings.sourceLanguageId },
                set: { settings.setSourceLanguage($0) }
            )) {
                ForEach(AppLanguage.sources) { language in
                    Text(languageMenuTitle(language)).tag(language.id)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity)

            Button {
                session.swap(settings: settings)
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(IconButtonStyle())
            .help("交换语言")
            .accessibilityLabel("交换语言")

            Picker("目标语言", selection: Binding(
                get: { settings.targetLanguageId },
                set: { settings.setTargetLanguage($0) }
            )) {
                ForEach(AppLanguage.targets) { language in
                    Text(languageMenuTitle(language)).tag(language.id)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity)

            Button {
                SettingsWindowController.shared.show(settings: settings)
            } label: {
                Image(systemName: "gearshape")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(IconButtonStyle())
            .keyboardShortcut(",", modifiers: .command)
            .help("设置")
            .accessibilityLabel("设置")
        }
        .padding(4)
        .background(PanelColor.mutedFill)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func languageMenuTitle(_ language: AppLanguage) -> String {
        if language.id == AppLanguage.auto.id {
            return language.name
        }
        return "\(language.name) · \(language.phoneticName)"
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if session.isTranslating {
                ProgressView()
                    .controlSize(.small)
                Text("正在翻译…")
                    .font(.system(size: 12))
                    .foregroundStyle(PanelColor.muted)
            } else {
                Text("停顿后自动翻译")
                    .font(.system(size: 12))
                    .foregroundStyle(PanelColor.muted)
            }
            Spacer(minLength: 8)
            Button("翻译") {
                session.translateNow(using: settings)
            }
            .keyboardShortcut(.return, modifiers: .command)
            .buttonStyle(TranslateButtonStyle())
            .disabled(session.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .help("翻译 (⌘↩)")
        }
    }

    private func textCard<Content: View, Actions: View>(
        title: String,
        phonetic: PhoneticLine?,
        notice: String?,
        @ViewBuilder content: () -> Content,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PanelColor.muted)
                Spacer()
                actions()
            }
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(PanelColor.card)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(PanelColor.border)
                }
            if let phonetic {
                phoneticRow(phonetic)
            }
            if let notice {
                Text(notice)
                    .font(.system(size: 12))
                    .foregroundStyle(PanelColor.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func phoneticRow(_ line: PhoneticLine) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(line.label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(PanelColor.primary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(PanelColor.primary.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 4))
            Text(line.text)
                .font(.system(size: 12))
                .foregroundStyle(PanelColor.muted)
                .textSelection(.enabled)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(line.label) \(line.text)")
    }

    private func speakButton(side: SpeechSide, text: String, language: AppLanguage, help: String) -> some View {
        let isSpeaking = speech.activeSide == side
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return Button {
            speech.toggle(text: text, language: language, side: side)
        } label: {
            Image(systemName: isSpeaking ? "stop.fill" : "speaker.wave.2")
                .frame(width: 22, height: 22)
        }
        .buttonStyle(IconButtonStyle(isActive: isSpeaking))
        .disabled(trimmed.isEmpty && !isSpeaking)
        .help(isSpeaking ? "停止朗读" : help)
        .accessibilityLabel(isSpeaking ? "停止朗读" : help)
        .accessibilityIdentifier(isSpeaking ? "stop-\(sideName(side))" : "speak-\(sideName(side))")
    }

    private func iconButton(
        _ systemName: String,
        help: String,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .frame(width: 22, height: 22)
        }
        .buttonStyle(IconButtonStyle())
        .disabled(disabled)
        .help(help)
        .accessibilityLabel(help)
    }

    private func sideName(_ side: SpeechSide) -> String {
        side == .source ? "source" : "output"
    }

    private func copyOutput() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(session.output, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            copied = false
        }
    }
}

private struct InputTextView: NSViewRepresentable {
    var text: String
    var onChange: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onChange: onChange)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true

        let textView = CallbackTextView()
        textView.isRichText = false
        textView.importsGraphics = false
        textView.font = .systemFont(ofSize: 14)
        textView.textColor = .labelColor
        textView.drawsBackground = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.textContainerInset = NSSize(width: 4, height: 6)
        textView.isEditable = true
        textView.isSelectable = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.string = text
        textView.onTextChange = { context.coordinator.onChange($0) }

        scrollView.documentView = textView
        context.coordinator.textView = textView

        DispatchQueue.main.async {
            textView.window?.makeFirstResponder(textView)
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.onChange = onChange
        guard let textView = scrollView.documentView as? CallbackTextView else { return }
        textView.onTextChange = { context.coordinator.onChange($0) }
        guard textView.string != text else { return }
        let isEditing = textView.window?.firstResponder === textView
        if isEditing, !text.isEmpty { return }
        let selection = textView.selectedRanges
        textView.onTextChange = nil
        textView.string = text
        textView.onTextChange = { context.coordinator.onChange($0) }
        if !selection.isEmpty {
            textView.selectedRanges = selection
        }
    }

    final class Coordinator {
        var onChange: (String) -> Void
        weak var textView: CallbackTextView?

        init(onChange: @escaping (String) -> Void) {
            self.onChange = onChange
        }
    }
}

private final class CallbackTextView: NSTextView {
    var onTextChange: ((String) -> Void)?

    override func didChangeText() {
        super.didChangeText()
        onTextChange?(string)
    }
}
