import AppKit
import SwiftUI

struct WindowChromeConfigurator: NSViewRepresentable {
    let title: String

    func makeNSView(context: Context) -> NSView {
        let v = WindowObserverView()
        v.configureWindow = { w in
            w.title = title; w.appearance = NSAppearance(named: .aqua); w.backgroundColor = DesignTokens.nsStone
            w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.isMovableByWindowBackground = true
            if w.toolbar == nil {
                let tb = NSToolbar(identifier: "RimeKitUnifiedTitlebar")
                tb.showsBaselineSeparator = false
                w.toolbar = tb
                w.toolbarStyle = .unified
            }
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

/// Converts vertical mouse-wheel scrolling into horizontal scrolling for the enclosing SwiftUI horizontal `ScrollView`.
struct HorizontalWheelScrollBridge: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { HorizontalWheelScrollView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

private final class HorizontalWheelScrollView: NSView {
    private var monitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { installMonitor() } else { removeMonitor() }
    }

    deinit { removeMonitor() }

    private func installMonitor() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            self?.handleScroll(event) ?? event
        }
    }

    private func removeMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
    }

    private func handleScroll(_ event: NSEvent) -> NSEvent? {
        guard let window, event.window === window, !isHiddenOrHasHiddenAncestor,
              let scrollView = resolveScrollView() else { return event }
        let loc = scrollView.convert(event.locationInWindow, from: nil)
        guard scrollView.bounds.contains(loc) else { return event }

        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY
        // Let native horizontal gestures (trackpad two-finger swipe / Shift+wheel) pass through untouched.
        guard dy != 0, abs(dy) > abs(dx) else { return event }

        let clipView = scrollView.contentView
        let docWidth = scrollView.documentView?.frame.width ?? 0
        let maxX = max(0, docWidth - clipView.bounds.width)
        guard maxX > 0 else { return event }

        let step = event.hasPreciseScrollingDeltas ? dy : dy * 32
        let cur = clipView.bounds.origin
        let nextX = min(maxX, max(0, cur.x - step))
        if abs(nextX - cur.x) > 0.01 {
            clipView.scroll(to: NSPoint(x: nextX, y: cur.y))
            scrollView.reflectScrolledClipView(clipView)
        }
        return nil
    }

    private func resolveScrollView() -> NSScrollView? {
        if let sv = enclosingScrollView { return sv }
        return superview.flatMap(Self.findScrollView(in:))
    }

    private static func findScrollView(in view: NSView) -> NSScrollView? {
        if let sv = view as? NSScrollView { return sv }
        for sub in view.subviews {
            if let found = findScrollView(in: sub) { return found }
        }
        return nil
    }
}
