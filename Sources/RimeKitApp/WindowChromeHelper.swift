import AppKit
import SwiftUI

struct WindowChromeConfigurator: NSViewRepresentable {
    let title: String

    func makeNSView(context: Context) -> NSView {
        let v = WindowObserverView()
        v.configureWindow = { w in
            w.title = title; w.appearance = NSAppearance(named: .aqua); w.backgroundColor = DesignTokens.nsStone
            w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.isMovableByWindowBackground = true
            w.minSize = NSSize(width: 960, height: 640)
            DispatchQueue.main.async { w.makeFirstResponder(nil) }
        }
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) { if let w = nsView.window, w.title != title { w.title = title } }
}

private final class WindowObserverView: NSView {
    var configureWindow: ((NSWindow) -> Void)?
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if let window { configureWindow?(window) } }
}

struct VisualEffectBackdrop: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    let isDark: Bool

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView(); v.state = .active; v.material = material; v.blendingMode = blendingMode
        v.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua); return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material; nsView.blendingMode = blendingMode; nsView.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
    }
}
