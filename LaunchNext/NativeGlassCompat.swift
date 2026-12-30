import AppKit

/// AppKit Liquid Glass on macOS 26 and later; `NSVisualEffectView` on older systems.
/// Views are typed as `NSView` so callers can store them without availability checks.
@MainActor
enum NativeGlass {
    enum Style {
        case regular
        case clear
    }

    static var isAvailable: Bool {
        if #available(macOS 26.0, *) { return true }
        return false
    }

    static func makeView(style: Style, frame: NSRect = .zero) -> NSView {
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: frame)
            glass.style = style == .clear ? .clear : .regular
            return glass
        }
        let effect = NSVisualEffectView(frame: frame)
        effect.material = .popover
        effect.blendingMode = .withinWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.masksToBounds = true
        return effect
    }

    static func setContentView(_ content: NSView, in view: NSView) {
        if #available(macOS 26.0, *), let glass = view as? NSGlassEffectView {
            glass.contentView = content
            return
        }
        embed(content, in: view)
    }

    static func cornerRadius(of view: NSView) -> CGFloat {
        if #available(macOS 26.0, *), let glass = view as? NSGlassEffectView {
            return glass.cornerRadius
        }
        return view.layer?.cornerRadius ?? 0
    }

    static func setCornerRadius(_ radius: CGFloat, on view: NSView) {
        if #available(macOS 26.0, *), let glass = view as? NSGlassEffectView {
            glass.cornerRadius = radius
            return
        }
        view.wantsLayer = true
        view.layer?.cornerRadius = radius
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
    }

    /// Groups glass views so they render and merge together. Older systems get a plain view.
    static func makeContainer(content: NSView) -> NSView {
        if #available(macOS 26.0, *) {
            let container = NSGlassEffectContainerView()
            container.spacing = 0
            container.contentView = content
            return container
        }
        let container = NSView()
        embed(content, in: container)
        return container
    }

    static func containerContent(of container: NSView) -> NSView? {
        if #available(macOS 26.0, *), let glass = container as? NSGlassEffectContainerView {
            return glass.contentView
        }
        return container.subviews.first
    }

    private static func embed(_ content: NSView, in view: NSView) {
        content.frame = view.bounds
        content.autoresizingMask = [.width, .height]
        view.addSubview(content)
    }
}
