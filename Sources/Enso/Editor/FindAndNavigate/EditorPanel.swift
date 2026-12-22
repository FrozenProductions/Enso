import SwiftUI

struct EditorPanel: View {
    nonisolated static let inset: CGFloat = 4
    nonisolated static let cornerRadius: CGFloat = 16

    let workspace: ScriptWorkspace
    let notchWidth: CGFloat
    @EnvironmentObject private var general: Preferences
    @EnsoReduceMotion private var reduceMotion

    var body: some View {
        let search = workspace.search
        let isFinding = search.isVisible
        let isVisible = isFinding || workspace.goToLine.isVisible
        let canAnimate = !reduceMotion && general.duration > 0
        let noMatches = isFinding && !search.query.isEmpty && !search.canNavigate
        let invalidAttempts = workspace.goToLine.isVisible ? workspace.goToLine.invalidAttempts : 0
        let hasError = noMatches || invalidAttempts > 0
        let resize: Animation? = canAnimate ? .spring(duration: 0.3, bounce: 0.18) : nil
        let drop: Animation? = canAnimate ? .easeInOut(duration: 0.38) : nil
        VStack(spacing: 0) {
            if isVisible {
                VStack(spacing: 0) {
                    if isFinding {
                        EditorSearchBar(search: search, canAnimate: canAnimate)
                    } else {
                        GoToLineBar(destination: workspace.goToLine)
                    }
                }
                // Resize the panel without retaining the outgoing controls during the spring.
                .transaction(value: isFinding) { transaction in
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .padding(Self.inset)
                .frame(width: isFinding ? 340 : 250)
                .clipped()
                .overlay {
                    RoundedRectangle(cornerRadius: Self.cornerRadius, style: .circular)
                        .strokeBorder(.red.opacity(hasError ? 0.5 : 0), lineWidth: 1)
                        .shadow(color: .red.opacity(invalidAttempts > 0 ? 0.8 : 0), radius: 4)
                        .allowsHitTesting(false)
                }
                .padding(.top, NotchDrop.gap)
                .transition(.notchDrop(width: notchWidth))
            }
            if let notice = workspace.notice {
                Label(notice.message, systemImage: notice.isFailure ? "exclamationmark.triangle" : "checkmark")
                    .multilineTextAlignment(.center)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .padding(.top, NotchDrop.gap)
                    .transition(.notchDrop(width: notchWidth))
                    .allowsHitTesting(false)
                    .task(id: notice.deadline) {
                        do { try await Task.sleep(until: notice.deadline, clock: .continuous) }
                        catch { return }
                        if workspace.notice?.deadline == notice.deadline {
                            workspace.notice = nil
                        }
                    }
            }
        }
        .animation(drop, value: isVisible)
        .animation(drop, value: workspace.notice != nil)
        .animation(resize, value: isFinding)
        .animation(resize, value: search.isReplacing)
        .keyframeAnimator(initialValue: CGFloat.zero, trigger: noMatches ? 1 : invalidAttempts) { content, offset in
            content.offset(x: canAnimate && hasError ? offset : 0)
        } keyframes: { _ in
            CubicKeyframe(-3, duration: 0.05)
            CubicKeyframe(3, duration: 0.07)
            CubicKeyframe(0, duration: 0.07)
        }
    }
}

private extension AnyTransition {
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
        let radius = min(height / 2, EditorPanel.cornerRadius)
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
