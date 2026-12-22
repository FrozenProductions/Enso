import AppKit

/// Animates a clipped snapshot between the wheel and editor frames so the
/// live text view keeps its layout throughout the transition.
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
        if let view = editor.contentView {
            image.contents = Self.snapshot(of: view)
        }
    }

    /// Keep the default Retina editor sharp and limit larger transition images to about 8 MiB.
    private static let pixelBudget: CGFloat = 1920 * 1080

    static func snapshot(of view: NSView) -> CGImage? {
        let bounds = view.bounds
        guard !bounds.isEmpty else { return nil }
        let backing = view.convertToBacking(bounds)
        let bitmap: NSBitmapImageRep?
        if backing.width * backing.height <= pixelBudget {
            bitmap = view.bitmapImageRepForCachingDisplay(in: bounds)
        } else {
            let scale = sqrt(pixelBudget / (bounds.width * bounds.height))
            bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: max(1, Int(bounds.width * scale)),
                pixelsHigh: max(1, Int(bounds.height * scale)), bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
            // Map the full point-space bounds into the smaller bitmap without resizing the editor.
            bitmap?.size = bounds.size
        }
        guard let bitmap else { return nil }
        view.cacheDisplay(in: bounds, to: bitmap)
        return bitmap.cgImage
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
        let hole = WheelGeometry.ringRadii(for: ring.width).lowerBound * max(0, 1 - progress * 2)
        let path = CGMutablePath()
        path.addRoundedRect(in: rect, cornerWidth: radius, cornerHeight: radius)
        if hole > 0 {
            path.addEllipse(in: CGRect(x: rect.midX - hole, y: rect.midY - hole, width: 2 * hole, height: 2 * hole))
        }
        self.path = path
    }
}
