import AppKit
import SwiftUI

enum DesignTokens {
    static let stone = Color(hex: 0xEAE7E1)
    static let dock = Color(hex: 0xFAF9F6)
    static let tile = Color(hex: 0xF3F1EC)
    static let white = Color(hex: 0xFFFFFF)
    static let ink = Color(hex: 0x1F2421)
    static let muted = Color(hex: 0x5C635E)
    static let quiet = Color(hex: 0x8C928E)
    static let sage = Color(hex: 0x3D6B59)
    static let sageDark = Color(hex: 0x355E4E)
    static let sageSoft = Color(hex: 0x3D6B59, alpha: 0.10)
    static let whisper = Color(hex: 0x1F2421, alpha: 0.10)
    static let hair = Color(hex: 0x1F2421, alpha: 0.07)
    static let track = Color(hex: 0x1F2421, alpha: 0.045)
    static let chipFill = Color(hex: 0x1F2421, alpha: 0.035)
    static let ok = Color(hex: 0x2F6F4E)
    static let err = Color(hex: 0xB84233)

    static let nsStone = NSColor(srgbRed: 0xEA/255, green: 0xE7/255, blue: 0xE1/255, alpha: 1)
    static let nsInk = NSColor(srgbRed: 0x1F/255, green: 0x24/255, blue: 0x21/255, alpha: 1)
    static let nsQuiet = NSColor(srgbRed: 0x8C/255, green: 0x92/255, blue: 0x8E/255, alpha: 1)
    static let nsSage = NSColor(srgbRed: 0x3D/255, green: 0x6B/255, blue: 0x59/255, alpha: 1)

    static let appTitleFont = Font.custom("PingFang SC", size: 14).weight(.semibold)
    static let tabFont = Font.custom("PingFang SC", size: 13).weight(.medium)
    static let tabActiveFont = Font.custom("PingFang SC", size: 13).weight(.semibold)
    static let bodySemiboldFont = Font.custom("PingFang SC", size: 13.5).weight(.semibold)
    static let labelFont = Font.custom("PingFang SC", size: 12)
    static let labelMediumFont = Font.custom("PingFang SC", size: 12).weight(.medium)
    static let labelSemiboldFont = Font.custom("PingFang SC", size: 12).weight(.semibold)
    static let captionFont = Font.custom("PingFang SC", size: 11.5)
    static let captionMediumFont = Font.custom("PingFang SC", size: 11.5).weight(.medium)
    static let captionSemiboldFont = Font.custom("PingFang SC", size: 11.5).weight(.semibold)
    static let logFont = Font.custom("PingFang SC", size: 12)

    static let buttonRadius: CGFloat = 8
    static let tileRadius: CGFloat = 12
    static let dockRadius: CGFloat = 18
    static let dockMaxWidth: CGFloat = 920
    static let trialPillWidth: CGFloat = 380
    static let trialPillHeight: CGFloat = 40
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
}

struct SagePrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var height: CGFloat = 28

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DesignTokens.labelSemiboldFont)
            .foregroundStyle(isEnabled ? DesignTokens.dock : DesignTokens.muted)
            .padding(.horizontal, 14).frame(height: height)
            .background(RoundedRectangle(cornerRadius: DesignTokens.buttonRadius, style: .continuous).fill(!isEnabled ? Color(hex: 0x3D6B59, alpha: 0.14) : (configuration.isPressed ? DesignTokens.sageDark : DesignTokens.sage)))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.buttonRadius, style: .continuous).strokeBorder(isEnabled ? DesignTokens.sageDark : Color(hex: 0x3D6B59, alpha: 0.18), lineWidth: 1))
            .shadow(color: isEnabled ? Color(hex: 0x3D6B59, alpha: 0.22) : .clear, radius: 3, x: 0, y: 2)
            .scaleEffect(!reduceMotion && configuration.isPressed && isEnabled ? 0.97 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
            .contentShape(RoundedRectangle(cornerRadius: DesignTokens.buttonRadius, style: .continuous))
    }
}

struct WarmQuietButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var height: CGFloat = 28

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DesignTokens.labelMediumFont).foregroundStyle(DesignTokens.muted)
            .padding(.horizontal, 12).frame(height: height)
            .background(RoundedRectangle(cornerRadius: DesignTokens.buttonRadius, style: .continuous).fill(configuration.isPressed && isEnabled ? Color(hex: 0x1F2421, alpha: 0.05) : .clear))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.buttonRadius, style: .continuous).strokeBorder(Color(hex: 0x1F2421, alpha: 0.12), lineWidth: 1))
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(!reduceMotion && configuration.isPressed && isEnabled ? 0.97 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
            .contentShape(RoundedRectangle(cornerRadius: DesignTokens.buttonRadius, style: .continuous))
    }
}

struct StatusPillButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DesignTokens.captionMediumFont).foregroundStyle(DesignTokens.muted)
            .padding(.horizontal, 10).frame(height: 26)
            .background(Capsule().fill(DesignTokens.dock.opacity(configuration.isPressed ? 0.95 : 0.72)))
            .overlay(Capsule().strokeBorder(Color(hex: 0x1F2421, alpha: 0.08), lineWidth: 1))
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.97 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

struct DockQuickChipButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DesignTokens.captionFont).foregroundStyle(DesignTokens.muted)
            .padding(.horizontal, 10).frame(height: 26)
            .background(RoundedRectangle(cornerRadius: DesignTokens.buttonRadius, style: .continuous).fill(configuration.isPressed ? DesignTokens.track : DesignTokens.chipFill))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.buttonRadius, style: .continuous).strokeBorder(DesignTokens.hair, lineWidth: 1))
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.97 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
            .contentShape(RoundedRectangle(cornerRadius: DesignTokens.buttonRadius, style: .continuous))
    }
}
