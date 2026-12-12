import AppKit
import SwiftUI

struct SettingsView: View {
    var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            settingRow("接口") {
                Picker("接口", selection: presetBinding) {
                    ForEach(ProviderPreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }

            settingRow("接口地址") {
                TextField("http://127.0.0.1:11434/v1", text: Binding(
                    get: { settings.baseURL },
                    set: { settings.setBaseURL($0) }
                ))
                .textFieldStyle(.roundedBorder)
            }

            settingRow("模型") {
                TextField("qwen2.5", text: Binding(
                    get: { settings.model },
                    set: { settings.setModel($0) }
                ))
                .textFieldStyle(.roundedBorder)
            }

            settingRow("API Key") {
                SecureField("本地接口可以留空", text: Binding(
                    get: { settings.apiKey },
                    set: { settings.setAPIKey($0) }
                ))
                .textFieldStyle(.roundedBorder)
            }

            Text("Ollama 默认 http://127.0.0.1:11434/v1，LM Studio 一般是 http://127.0.0.1:1234/v1。远程接口填写服务商的 Base URL 和 API Key。Key 只保存在本机钥匙串，本地接口可以留空。")
                .font(.system(size: 13))
                .foregroundStyle(PanelColor.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(width: 500, height: 420, alignment: .topLeading)
        .background(PanelColor.background)
        .foregroundStyle(PanelColor.foreground)
    }

    private func settingRow<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(PanelColor.muted)
            content()
        }
    }

    private var presetBinding: Binding<ProviderPreset> {
        Binding(
            get: { settings.preset },
            set: { settings.applyPreset($0) }
        )
    }
}

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private var window: NSWindow?

    func show(settings: AppSettings) {
        let host = NSHostingController(rootView: SettingsView(settings: settings))
        if let window {
            window.contentViewController = host
        } else {
            let window = NSWindow(contentViewController: host)
            window.title = "设置"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 500, height: 420))
            window.delegate = self
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentViewController = nil
    }
}
