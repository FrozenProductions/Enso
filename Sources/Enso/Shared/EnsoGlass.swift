import SwiftUI

struct EnsoGlass<S: Shape>: View {
    let shape: S
    var clearBackdrop: Color? = nil
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            if reduceTransparency {
                shape.fill(Color(nsColor: .windowBackgroundColor))
            } else if #available(macOS 26, *) {
                if let clearBackdrop {
                    Color.clear.glassEffect(.clear, in: shape)
                        .background(clearBackdrop, in: shape)
                } else {
                    Color.clear.glassEffect(.regular, in: shape)
                }
            } else {
                GeometryReader { proxy in
                    FrostedBackdrop(shape: shape, size: proxy.size)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
                .opacity(0.72)
                .overlay { if let clearBackdrop { shape.fill(clearBackdrop) } }
                .overlay { shape.stroke(.primary.opacity(0.14), lineWidth: 1) }
            }
        }
        .allowsHitTesting(false)
    }
}

private struct FrostedBackdrop<S: Shape>: NSViewRepresentable {
    let shape: S
    let size: CGSize

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .menu
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = true
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        guard size.width > 0, size.height > 0, view.maskImage?.size != size else { return }
        // Mask the blur itself to leave the wheel's center and corners clear.
        let path = shape.path(in: CGRect(origin: .zero, size: size)).cgPath
        view.maskImage = NSImage(size: size, flipped: true) { _ in
            let mask = NSBezierPath(cgPath: path)
            mask.windingRule = .evenOdd
            NSColor.white.setFill()
            mask.fill()
            return true
        }
    }
}
