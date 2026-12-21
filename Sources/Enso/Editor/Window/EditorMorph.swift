import AppKit

// The wheel and editor are separate windows. Clip an in-memory image of the
// editor between their screen frames so the text doesn't reflow during the move.
@MainActor
final class EditorMorph {
    private let overlay: NSPanel
    private let wheel: WheelPanel
    private let ring: CGRect
    private let destination: CGRect
    private let mask = CAShapeLayer()
    private let image = CALayer()
    private let opening: Bool
    private let duration: TimeInterval
    private var start: TimeInterval?
    private var completion: (() -> Void)?

    init(wheel: WheelPanel, editor: NSWindow, opening: Bool, duration: TimeInterval) {
        self.wheel = wheel
        self.opening = opening
        self.duration = duration
        let frame = wheel.frame.union(editor.frame)
        ring = wheel.ringFrame.offsetBy(dx: -frame.minX, dy: -frame.minY)
        destination = editor.frame.offsetBy(dx: -frame.minX, dy: -frame.minY)
        overlay = NSPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        overlay.backgroundColor = .clear
        overlay.isOpaque = false
        overlay.hasShadow = false
        overlay.ignoresMouseEvents = true
        overlay.hidesOnDeactivate = false
        overlay.animationBehavior = .none
        overlay.level = .floating
        overlay.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let surface = NSView(frame: CGRect(origin: .zero, size: frame.size))
        surface.wantsLayer = true
        overlay.contentView = surface
        mask.frame = surface.bounds
        mask.fillRule = .evenOdd
        surface.layer?.mask = mask
        surface.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        surface.layer?.addSublayer(image)

        editor.layoutIfNeeded()
        if let view = editor.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: bitmap)
            image.contents = bitmap.cgImage
        }
    }

    func run(completion: @escaping () -> Void) {
        self.completion = completion
        render(opening ? 0 : 1)
        overlay.orderFrontRegardless()
        guard let screen = wheel.screen ?? NSScreen.main else {
            overlay.orderOut(nil)
            completion()
            return
        }
        let link = screen.displayLink(target: self, selector: #selector(step(_:)))
        link.add(to: .main, forMode: .common)
    }

    @objc private func step(_ link: CADisplayLink) {
        let first = start ?? link.timestamp
        start = first
        let time = min(1, (link.timestamp - first) / duration)
        let progress = time * time * (3 - 2 * time)
        render(opening ? progress : 1 - progress)
        guard time >= 1 else { return }
        link.invalidate()
        overlay.orderOut(nil)
        completion?()
        completion = nil
    }

    private func render(_ progress: CGFloat) {
        let shape = MorphShape(ring: ring, destination: destination, progress: progress)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mask.path = shape.path
        image.frame = shape.rect
        image.opacity = Float(min(1, progress * 1.6))
        CATransaction.commit()
        overlay.alphaValue = min(1, progress * 4)
        wheel.alphaValue = max(0, 1 - progress * 3)
    }
}

struct MorphShape {
    let rect: CGRect
    let path: CGPath

    init(ring: CGRect, destination: CGRect, progress: CGFloat) {
        rect = CGRect(
            x: ring.minX + (destination.minX - ring.minX) * progress,
            y: ring.minY + (destination.minY - ring.minY) * progress,
            width: ring.width + (destination.width - ring.width) * progress,
            height: ring.height + (destination.height - ring.height) * progress)
        let radius = ring.width / 2 * (1 - progress) + 16 * progress
        let hole = ring.width * WheelGeometry.innerRadius / WheelGeometry.diameter * max(0, 1 - progress * 2)
        let path = CGMutablePath()
        path.addRoundedRect(in: rect, cornerWidth: radius, cornerHeight: radius)
        if hole > 0 {
            path.addEllipse(in: CGRect(x: rect.midX - hole, y: rect.midY - hole, width: 2 * hole, height: 2 * hole))
        }
        self.path = path
    }
}
