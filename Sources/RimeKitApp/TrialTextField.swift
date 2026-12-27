import AppKit
import SwiftUI

struct TrialTextField: View {
    @Binding var text: String
    var placeholder = "用鼠须管试打：例如 zhongguo"
    @State private var isFocused = false

    var body: some View {
        HStack(spacing: 8) {
            TrialTextFieldRepresentable(text: $text, placeholder: placeholder, isFocused: $isFocused)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 13)).foregroundStyle(DesignTokens.quiet)
                }.buttonStyle(.plain).help("清空试打内容")
            }
        }
        .padding(.horizontal, 18)
        .frame(width: DesignTokens.trialPillWidth, height: DesignTokens.trialPillHeight)
        .background(Capsule().fill(DesignTokens.dock))
        .overlay(Capsule().strokeBorder(DesignTokens.whisper, lineWidth: 1))
        .overlay(Capsule().stroke(isFocused ? DesignTokens.sage : .clear, lineWidth: 2).padding(-2))
        .shadow(color: Color(hex: 0x1F2421, alpha: 0.05), radius: 8, x: 0, y: 4)
    }
}

private struct TrialTextFieldRepresentable: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    @Binding var isFocused: Bool

    func makeCoordinator() -> Coordinator { Coordinator(text: $text, isFocused: $isFocused) }

    func makeNSView(context: Context) -> PaddedTextField {
        let f = PaddedTextField()
        f.delegate = context.coordinator; f.isBordered = false; f.isBezeled = false; f.drawsBackground = false; f.focusRingType = .none
        f.textColor = DesignTokens.nsInk; f.font = FontCatalog.resolveNSFont(named: "PingFang SC", size: 13.5)
        f.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [.foregroundColor: DesignTokens.nsQuiet, .font: f.font!])
        f.usesSingleLineMode = true; f.cell?.isScrollable = true; f.cell?.wraps = false
        f.onFocusChange = { focused in DispatchQueue.main.async { context.coordinator.isFocused.wrappedValue = focused } }
        return f
    }

    func updateNSView(_ nsView: PaddedTextField, context: Context) { if nsView.stringValue != text { nsView.stringValue = text } }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>; var isFocused: Binding<Bool>
        init(text: Binding<String>, isFocused: Binding<Bool>) { self.text = text; self.isFocused = isFocused }
        func controlTextDidChange(_ obj: Notification) { if let f = obj.object as? NSTextField, text.wrappedValue != f.stringValue { text.wrappedValue = f.stringValue } }
        func controlTextDidBeginEditing(_ obj: Notification) {
            if let f = obj.object as? NSTextField, let e = f.currentEditor() as? NSTextView {
                e.isAutomaticSpellingCorrectionEnabled = false; e.isContinuousSpellCheckingEnabled = false
                e.isAutomaticQuoteSubstitutionEnabled = false; e.isAutomaticDashSubstitutionEnabled = false; e.isAutomaticTextReplacementEnabled = false
                e.insertionPointColor = DesignTokens.nsSage
            }
            isFocused.wrappedValue = true
        }
        func controlTextDidEndEditing(_ obj: Notification) { isFocused.wrappedValue = false }
    }
}

private final class PaddedTextField: NSTextField {
    var onFocusChange: ((Bool) -> Void)?
    override class var cellClass: AnyClass? { get { CenteredTextFieldCell.self } set {} }
    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let active = self.currentEditor() != nil && self.window?.firstResponder === self.currentEditor()
                if active, let e = self.currentEditor() as? NSTextView { e.insertionPointColor = DesignTokens.nsSage }
                self.onFocusChange?(active)
            }
        }
        return ok
    }
    override func resignFirstResponder() -> Bool { let r = super.resignFirstResponder(); if r { onFocusChange?(false) }; return r }
}

private final class CenteredTextFieldCell: NSTextFieldCell {
    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        let sz = cellSize(forBounds: rect)
        return NSRect(x: rect.origin.x, y: rect.origin.y + max(0, floor((rect.height - sz.height) / 2)), width: rect.width, height: sz.height)
    }
    override func edit(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, event: NSEvent?) { super.edit(withFrame: drawingRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate, event: event) }
    override func select(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, start selStart: Int, length selLength: Int) { super.select(withFrame: drawingRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate, start: selStart, length: selLength) }
}
