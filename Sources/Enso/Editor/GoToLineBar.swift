import SwiftUI

struct GoToLineBar: View {
    @Bindable var destination: GoToLine
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Go to line or line:column", text: $destination.query)
                .focused($isFocused)
                .onSubmit { destination.submit() }
                .padding(.horizontal, 10)
                .frame(height: 30)
            if let error = destination.error {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 10)
            }
        }
        .textFieldStyle(.plain)
        .autocorrectionDisabled()
        .padding(4)
        .frame(width: 250)
        .padding(.top, NotchDrop.gap)
        .task(id: destination.focusRequest) {
            await Task.yield()
            guard !Task.isCancelled, destination.isVisible else { return }
            isFocused = true
        }
    }
}

extension AnyTransition {
    static func notchDrop(width: CGFloat) -> AnyTransition {
        .modifier(
            active: NotchDrop(progress: 0, notchWidth: width),
            identity: NotchDrop(progress: 1, notchWidth: width))
    }
}

private struct NotchDrop: ViewModifier, Animatable {
    nonisolated static let gap: CGFloat = 8
    nonisolated static let release: CGFloat = 0.7
    var progress: CGFloat
    let notchWidth: CGFloat

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let stretch = min(progress / Self.release, 1)
        let settle = max(0, (progress - Self.release) / (1 - Self.release))
        let top = Self.gap * stretch * (1 + pow(1 - settle, 2))
        let shape = DropOutline(stretch: stretch, top: top, notchWidth: notchWidth)
        content
            .offset(y: top - Self.gap)
            .opacity(min(1, settle * 1.6))
            .background {
                shape.fill(.regularMaterial)
                    .shadow(color: .black.opacity(0.18 * progress), radius: 8, y: 3)
                shape.fill(.primary.opacity(0.09 * (1 - settle)))
            }
            .overlay {
                shape.stroke(.primary.opacity(0.12 * progress), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

private struct DropOutline: Shape {
    let stretch: CGFloat
    let top: CGFloat
    let notchWidth: CGFloat

    func path(in rect: CGRect) -> Path {
        guard stretch > 0 else { return Path() }
        // Exclude the notch's two 9-point shoulders and 14-point bottom corners.
        let originWidth = min(rect.width, max(44, notchWidth - 46))
        let width = originWidth + (rect.width - originWidth) * stretch * stretch
        let height = (rect.height - NotchDrop.gap) * stretch
        let left = rect.midX - width / 2
        let right = rect.midX + width / 2
        let bottom = top + height
        let radius = min(height / 2, 16)
        var path = Path()
        path.move(to: CGPoint(x: left + radius, y: top))
        // Pinch the bridge between the notch and the falling panel until it detaches.
        if stretch < 1 {
            let neck = originWidth / 2 * (1 - stretch)
            let waist = neck * (1 - stretch)
            path.addLine(to: CGPoint(x: rect.midX - neck, y: top))
            path.addCurve(to: CGPoint(x: rect.midX - neck, y: 0),
                          control1: CGPoint(x: rect.midX - waist, y: top),
                          control2: CGPoint(x: rect.midX - waist, y: 0))
            path.addLine(to: CGPoint(x: rect.midX + neck, y: 0))
            path.addCurve(to: CGPoint(x: rect.midX + neck, y: top),
                          control1: CGPoint(x: rect.midX + waist, y: 0),
                          control2: CGPoint(x: rect.midX + waist, y: top))
        }
        for (corner, next) in [
            (CGPoint(x: right, y: top), CGPoint(x: right, y: bottom)),
            (CGPoint(x: right, y: bottom), CGPoint(x: left, y: bottom)),
            (CGPoint(x: left, y: bottom), CGPoint(x: left, y: top)),
            (CGPoint(x: left, y: top), CGPoint(x: right, y: top)),
        ] {
            path.addArc(tangent1End: corner, tangent2End: next, radius: radius)
        }
        path.closeSubpath()
        return path
    }
}
