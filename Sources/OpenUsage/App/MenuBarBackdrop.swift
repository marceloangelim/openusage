import AppKit

/// A pill behind the status item's strip, either translucent or blurred, shown while the panel is
/// open or always. It takes the place of the system click highlight, which has uneven padding. The same gap surrounds the artwork on every side and the pill's radius is half its
/// height, so the pill's ends are concentric with the ends of the artwork.
@MainActor
final class MenuBarBackdrop {
    /// Gap between the artwork and the pill's edge, all around.
    static let padding: CGFloat = 4
    /// Space between the pill and the status item's own edge.
    static let edge: CGFloat = 2

    private let host = BackdropHost()

    /// Shows or removes the pill. With the pill on, the strip is drawn by a view above it, because a
    /// status button draws its image beneath its subviews.
    func update(
        button: NSButton, statusItem: NSStatusItem, appearance: MenuBarAppearance, isOpen: Bool, image: NSImage?
    ) {
        guard appearance.usesGlyphs, let image else {
            if host.superview != nil {
                host.removeFromSuperview()
                button.imagePosition = .imageOnly
                (button.cell as? NSButtonCell)?.highlightsBy = .contentsCellMask
            }
            if statusItem.length != NSStatusItem.variableLength { statusItem.length = NSStatusItem.variableLength }
            return
        }
        if host.superview == nil {
            host.frame = button.bounds
            host.autoresizingMask = [.width, .height]
            button.addSubview(host)
            button.imagePosition = .noImage
            // The pill replaces the system highlight, which is sized for the bare image.
            (button.cell as? NSButtonCell)?.highlightsBy = []
        }
        let padding = min(Self.padding, max(2, (button.bounds.height - 2 - image.size.height) / 2))
        host.show(image: image, padding: padding)
        let length = image.size.width + 2 * (padding + Self.edge)
        if abs(statusItem.length - length) > 0.5 { statusItem.length = length }
        host.pill.configure(
            material: appearance.backdropMaterial,
            visible: appearance.background == .always || isOpen
        )
    }
}

/// Fills the button, lets every click through, and centers the pill and the strip in it.
private final class BackdropHost: NSView {
    let pill = BackdropPill()
    private let imageView = NSImageView()
    private var padding: CGFloat = MenuBarBackdrop.padding

    override init(frame: NSRect) {
        super.init(frame: frame)
        imageView.imageScaling = .scaleNone
        imageView.contentTintColor = .labelColor
        addSubview(pill)
        addSubview(imageView)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(image: NSImage, padding: CGFloat) {
        if imageView.image !== image { imageView.image = image }
        self.padding = padding
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let size = imageView.image?.size else { return }
        let pillSize = NSSize(width: size.width + 2 * padding, height: size.height + 2 * padding)
        pill.frame = NSRect(
            x: ((bounds.width - pillSize.width) / 2).rounded(), y: ((bounds.height - pillSize.height) / 2).rounded(),
            width: pillSize.width, height: pillSize.height
        )
        pill.cornerRadius = pillSize.height / 2
        imageView.frame = NSRect(
            x: pill.frame.minX + padding, y: pill.frame.minY + padding, width: size.width, height: size.height
        )
    }
}

private final class BackdropPill: NSView {
    private let blur = NSVisualEffectView()
    private var material = MenuBarBackdropMaterial.blur
    var cornerRadius: CGFloat = 0 { didSet { layer?.cornerRadius = cornerRadius } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        blur.material = .menu
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.autoresizingMask = [.width, .height]
        addSubview(blur)
        alphaValue = 0
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        blur.frame = bounds
    }

    func configure(material: MenuBarBackdropMaterial, visible: Bool) {
        self.material = material
        blur.isHidden = material != .blur
        applySolidColor()
        let target: CGFloat = visible ? 1 : 0
        if alphaValue != target {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                animator().alphaValue = target
            }
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applySolidColor()
    }

    private func applySolidColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = material == .solid ? NSColor.labelColor.withAlphaComponent(0.16).cgColor : nil
        }
    }
}
