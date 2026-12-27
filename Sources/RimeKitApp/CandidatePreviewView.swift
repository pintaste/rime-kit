import AppKit
import RimeKitCore
import SwiftUI

struct CandidatePreviewView: View {
    let state: CandidatePreviewState
    let maxAvailableWidth: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var panelSize: CGSize = .zero
    private static let sampleWords = ["中国", "中过", "钟国", "忠国", "种过", "重国", "中果", "终过", "钟过"]

    private func color(_ hex: String?, fallback: Color) -> Color { hex.flatMap(RGBAColor.parseRimeHex)?.swiftUIColor ?? fallback }
    private var candidateTextRGBA: RGBAColor { state.candidateTextColorHex.flatMap(RGBAColor.parseRimeHex) ?? RGBAColor(r: 17/255, g: 17/255, b: 17/255) }
    private var isDarkSkin: Bool { (candidateTextRGBA.r + candidateTextRGBA.g + candidateTextRGBA.b) * 255 > 380 }
    private var backRGBA: RGBAColor { state.backColorHex.flatMap(RGBAColor.parseRimeHex) ?? RGBAColor(r: 1, g: 1, b: 1) }
    private var scaleFactor: CGFloat { let safe = max(1, maxAvailableWidth - 48); return panelSize.width > safe && panelSize.width > 0 ? safe / panelSize.width : 1 }

    var body: some View {
        candidatePanel.fixedSize()
            .background(GeometryReader { g in Color.clear.onAppear { panelSize = g.size }.onChange(of: g.size) { _, s in panelSize = s } })
            .scaleEffect(scaleFactor).id(state.schemeId).transition(.opacity)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: state.schemeId)
    }

    @ViewBuilder
    private var candidatePanel: some View {
        let drawn = state.resolved
        let words = Array(Self.sampleWords.prefix(state.pageSize))
        let wordFont = Font(FontCatalog.resolveNSFont(named: state.fontFace, size: drawn.fontPoint))
        let labelFont = Font(FontCatalog.resolveNSFont(named: state.fontFace, size: drawn.labelFontPoint))
        let commentFont = Font(FontCatalog.resolveNSFont(named: state.fontFace, size: max(9, drawn.fontPoint * 0.78)))
        let text = candidateTextRGBA.swiftUIColor
        let label = color(state.labelColorHex, fallback: text)
        let comment = color(state.commentTextColorHex, fallback: label)
        let hiBg = color(state.hilitedBackColorHex, fallback: .clear)
        let hiText = color(state.hilitedTextColorHex, fallback: text)
        let hiLabel = color(state.hilitedLabelColorHex, fallback: hiText)
        let hiComment = color(state.hilitedCommentColorHex, fallback: comment)
        let items = ForEach(Array(words.enumerated()), id: \.offset) { idx, word in
            let on = idx == 0
            HStack(alignment: .firstTextBaseline, spacing: max(4, drawn.fontPoint * 0.35)) {
                Text(state.labelStyle == "dot" ? "\(idx + 1)." : "\(idx + 1)").font(labelFont).monospacedDigit().foregroundStyle(on ? hiLabel : label)
                Text(word).font(wordFont).foregroundStyle(on ? hiText : text)
                if idx == 0 || idx == 3 { Text(idx == 0 ? "名词" : "动词").font(commentFont).foregroundStyle(on ? hiComment : comment) }
            }
            .fixedSize().padding(.vertical, on ? 1 : 0).padding(.horizontal, on ? 5 : 0)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: drawn.hilitedCornerRadius, style: .continuous).fill(hiBg)
                        .shadow(color: drawn.highlightShadow > 0 ? Color.black.opacity(0.28) : .clear, radius: drawn.highlightShadow, x: 0, y: 1)
                }
            }
        }

        VStack(alignment: .leading, spacing: drawn.lineSpacing) {
            if drawn.showPreedit {
                Text("zhong'guo").font(Font(FontCatalog.resolveNSFont(named: state.fontFace, size: max(10, drawn.fontPoint * 0.85)))).foregroundStyle(text.opacity(0.72))
            }
            if drawn.layout == .linear { HStack(alignment: .firstTextBaseline, spacing: drawn.lineSpacing) { items } }
            else { VStack(alignment: .leading, spacing: drawn.lineSpacing) { items } }
        }
        .padding(.horizontal, drawn.edgeInset.width).padding(.vertical, drawn.edgeInset.height)
        .background {
            ZStack {
                if backRGBA.a < 0.99 {
                    VisualEffectBackdrop(material: .hudWindow, blendingMode: .withinWindow, isDark: isDarkSkin)
                    if isDarkSkin { Color(hex: 0x1B1D22, alpha: 0.78) }
                }
                backRGBA.swiftUIColor
            }.clipShape(RoundedRectangle(cornerRadius: drawn.cornerRadius, style: .continuous))
        }
        .overlay {
            if let bc = state.borderColorHex.flatMap(RGBAColor.parseRimeHex)?.swiftUIColor {
                RoundedRectangle(cornerRadius: drawn.cornerRadius, style: .continuous).strokeBorder(bc, lineWidth: 1)
            } else {
                RoundedRectangle(cornerRadius: drawn.cornerRadius, style: .continuous).strokeBorder(Color(hex: 0x1F2421, alpha: 0.08), lineWidth: 0.5)
            }
        }
        .shadow(color: Color(hex: 0x1F2421, alpha: 0.14), radius: 20, x: 0, y: 16)
        .shadow(color: Color(hex: 0x1F2421, alpha: 0.06), radius: 3, x: 0, y: 2)
    }
}

extension RGBAColor {
    var swiftUIColor: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }
}
