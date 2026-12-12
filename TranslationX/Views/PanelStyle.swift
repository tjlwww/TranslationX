import AppKit
import SwiftUI

enum PanelColor {
    static let background = Color(nsColor: dynamic(light: 0xF8FAFC, dark: 0x0B1220))
    static let card = Color(nsColor: dynamic(light: 0xFFFFFF, dark: 0x111827))
    static let foreground = Color(nsColor: dynamic(light: 0x0F172A, dark: 0xF8FAFC))
    static let muted = Color(nsColor: dynamic(light: 0x475569, dark: 0xCBD5E1))
    static let border = Color(nsColor: dynamic(light: 0xE4E7EB, dark: 0x334155))
    static let primary = Color(nsColor: dynamic(light: 0x1E3A5F, dark: 0xBFDBFE))
    static let primaryFill = Color(nsColor: dynamic(light: 0x1E3A5F, dark: 0x1E3A8A))
    static let onPrimary = Color.white
    static let destructive = Color(nsColor: dynamic(light: 0xDC2626, dark: 0xFCA5A5))
    static let mutedFill = Color(nsColor: dynamic(light: 0xF1F3F5, dark: 0x1F2937))
    static let warning = Color(nsColor: dynamic(light: 0x9A3412, dark: 0xFDBA74))

    private static func dynamic(light: UInt32, dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .aqua])
            return nsColor(match == .darkAqua ? dark : light)
        }
    }

    private static func nsColor(_ hex: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

struct IconButtonStyle: ButtonStyle {
    var isActive = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(isActive ? PanelColor.primary : PanelColor.muted)
            .frame(width: 28, height: 28)
            .background(configuration.isPressed || isActive ? PanelColor.mutedFill : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct TranslateButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(PanelColor.onPrimary)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(PanelColor.primaryFill.opacity(configuration.isPressed ? 0.82 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
