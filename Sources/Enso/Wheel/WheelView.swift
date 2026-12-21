import SwiftUI

struct WheelView: View {
    private let innerRadius = WheelGeometry.innerRadius
    @ObservedObject private var preferences = Preferences.shared
    var navigation = WheelNavigation()
    var diameter = WheelGeometry.diameter
    private var ratio: CGFloat { diameter / WheelGeometry.diameter }
    private var screen: WheelScreen { navigation.screen }
    /// Supplies a fallback highlight for previews and suppresses live executor monitoring.
    @State private var previewReady = false
    @State private var pointer: CGPoint?
    @State private var pointerOption: WheelOption?
    @State private var highlight: WheelHighlight?
    @State private var isInside = false
    var previewOption: WheelOption? = nil
    var onActivate: ((WheelOption) -> Void)? = nil
    var onSectorCross: (() -> Void)? = nil
    private var hovered: WheelOption? {
        if previewOption != nil, let focus = navigation.visibleFocus { return focus }
        return isInside ? pointerOption : previewOption
    }
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tooltip: WheelOption? {
        guard navigation.reorder == nil, preferences.labels, let hovered, screen.options.contains(hovered) else { return nil }
        return hovered
    }

    private var screenTitle: String? {
        switch screen {
        case .main, .scripts: nil
        case .scriptActions(let file, _): file.name
        case .library(let page):
            page.files.isEmpty ? "No scripts yet" : "Scripts  \(page.index + 1)/\(page.count)"
        }
    }

    private var usesClearGlass: Bool {
        if #available(macOS 26, *) { return !reduceTransparency }
        return false
    }

    private var backdropColor: Color { colorScheme == .dark ? .black : .white }
    private var backdrop: Color { backdropColor.opacity(preferences.glassDimming) }
    private var glassShadow: Color { usesClearGlass ? backdropColor.opacity(0.85) : .clear }

    var body: some View {
        let entrance = WheelEntrance(milliseconds: preferences.duration, reduceMotion: reduceMotion)
        let pose = WheelPose(presented: navigation.isPresented || previewReady)
        let ringDiameter = diameter * pose.progress
        ZStack {
            // Resize the material itself. A transform on its ancestor flattens the desktop backdrop.
            EnsoGlass(shape: WheelRing(), clearBackdrop: backdrop)
                .frame(width: ringDiameter, height: ringDiameter)
            items(for: screen, rotation: pose.rotation)
                .animation(reduceMotion ? nil : .easeInOut(duration: preferences.duration / 1000), value: screen)
                .opacity(pose.progress)
                .scaleEffect(ringDiameter / WheelGeometry.diameter)
            centerLabel
                .foregroundStyle(.primary)
                .shadow(color: glassShadow, radius: 1.5, y: 1)
                .opacity(pose.progress)
                .background {
                    GeometryReader { proxy in
                        EnsoGlass(shape: Capsule(), clearBackdrop: backdrop)
                            .frame(width: proxy.size.width * pose.progress, height: proxy.size.height * pose.progress)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .allowsHitTesting(false)
            if previewOption == nil && onActivate != nil && tooltip == nil && screenTitle == nil {
                let executor = Executor.shared
                Image(systemName: executor.isAttached ? "link.circle.fill" : "link.badge.plus")
                    .font(.system(size: 17 * ratio, weight: .semibold))
                    .foregroundStyle(executor.isAttached ? Color.green : Color.secondary)
                    .padding(4 * ratio)
                    .background(.regularMaterial, in: Circle())
                    .help(executor.status)
                    .accessibilityLabel(executor.status)
                    .transition(.identity)
                    .opacity(pose.progress)
            }
        }
        .frame(width: diameter, height: diameter)
        .overlay {
            if let drag = navigation.reorder {
                WheelOption.file(drag.file).icon
                    .padding(6)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                    .shadow(radius: 4, y: 2)
                    .scaleEffect(ratio)
                    .offset(x: drag.pointer.x, y: drag.pointer.y)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        // Keep hover coordinates and AppKit click targets stable throughout the animation.
        .contentShape(Rectangle())
        .task(id: navigation.isPresented) {
            guard previewOption == nil, onActivate != nil, navigation.isPresented else { return }
            do { try await Executor.shared.monitor() }
            catch is CancellationError { return }
            catch { NSLog("Executor monitoring stopped: %@", error.localizedDescription) }
        }
        .onAppear {
            guard previewOption != nil else { return }
            withAnimation(entrance.expansion) { previewReady = true }
        }
        .onContinuousHover { phase in
            switch phase {
            case .active(let point):
                if previewOption != nil, point != pointer { navigation.showsFocus = false }
                let next = option(at: point)
                if next != pointerOption { notifySectorCross(from: pointer, to: next) }
                pointer = point
                updateHover(next)
            case .ended:
                pointer = nil
                updateHover(nil, inside: false)
            }
        }
        .onChange(of: navigation.visibleFocus) {
            guard previewOption != nil else { return }
            updateHover(pointerOption, inside: isInside, screenChanged: true)
        }
        .onChange(of: navigation.reorder?.pointer) { _, offset in
            guard let offset else { return }
            let point = CGPoint(x: diameter / 2 + offset.x, y: diameter / 2 + offset.y)
            pointer = point
            updateHover(option(at: point))
        }
        .onChange(of: screen) {
            // Keep the accumulated rotation across screens, including turns past 360°.
            updateHover(pointer.flatMap { option(at: $0) }, inside: pointer != nil, screenChanged: true)
        }
    }

    private func items(for screen: WheelScreen, rotation: Angle) -> some View {
        ZStack {
            if let hovered, let slice = screen.sectors.first(where: { $0.option == hovered }) {
                let sector = WheelSector(innerRadius: innerRadius, degrees: slice.width)
                sector.fill(
                    LinearGradient(
                        colors: [preferences.accent.color.opacity(0.52), preferences.accent.color.opacity(0.24)],
                        startPoint: .top, endPoint: .center)
                )
                .overlay(sector.stroke(.white.opacity(0.55), lineWidth: 1))
                .opacity(preferences.opacity)
                .rotationEffect(.degrees(highlight?.rotation ?? slice.center))
                .id(highlight?.transitionID ?? 0)
                .transition(
                    .modifier(
                        active: RadialReveal(innerRadius: innerRadius, progress: 0),
                        identity: RadialReveal(innerRadius: innerRadius, progress: 1)
                    )
                )
                .allowsHitTesting(false)
            }
            if case .scriptActions = screen {
                Path { path in
                    let center = CGPoint(x: WheelGeometry.diameter / 2, y: WheelGeometry.diameter / 2)
                    for slice in screen.sectors {
                        let angle = slice.center - slice.width / 2
                        path.move(to: WheelGeometry.point(center: center, angle: angle, radius: innerRadius + 2))
                        path.addLine(to: WheelGeometry.point(center: center, angle: angle,
                                                            radius: WheelGeometry.diameter / 2 - 2))
                    }
                }
                .stroke(.primary.opacity(0.25), lineWidth: 1)
                .rotationEffect(rotation)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            ZStack {
                ForEach(screen.sectors, id: \.option) { slice in
                    let option = slice.option
                    let isHovered = hovered == option
                    let isDragged = navigation.reorder.map { option == .file($0.file) } ?? false
                    Button { onActivate?(option) } label: { option.icon }
                        .buttonStyle(.plain)
                        .disabled(!screen.isEnabled(option))
                        .accessibilityLabel(primaryLabel(option))
                        .overlay { focusRing(option) }
                        .opacity(screen.isEnabled(option) && !isDragged ? 1 : 0.3)
                        .font(.system(size: 32, weight: .regular))
                        .foregroundStyle(.primary)
                        .compositingGroup()
                        .shadow(color: glassShadow, radius: 1.5, y: 1)
                        .scaleEffect(isHovered && preferences.zoom && !reduceMotion ? 1.08 : 1)
                        .rotationEffect(.radians(-rotation.radians))
                        .position(WheelGeometry.iconCenter(angle: slice.center))
                }
            }
            // Anchor to the ring’s coordinate space, even when the screen contains differently sized labels.
            .frame(width: WheelGeometry.diameter, height: WheelGeometry.diameter)
            // Orbit the icons while the inverse rotation above keeps each glyph upright.
            .rotationEffect(rotation)
            .id(screen)
            .transition(.scale(scale: screen == .scripts ? 0.72 : 1.15).combined(with: .opacity))
        }
        .frame(width: WheelGeometry.diameter, height: WheelGeometry.diameter)
        .animation(reduceMotion ? nil : .easeOut(duration: preferences.duration / 1000), value: hovered)
    }

    private func primaryLabel(_ option: WheelOption) -> String {
        switch option {
        case .file(let file): "Actions for " + file.url.lastPathComponent
        case .scriptAction(.execute, _): "Execute"
        case .scriptAction(.trash, let file): "Delete " + file.url.lastPathComponent + ", move to Trash"
        case .scriptAction(let action, let file): action.title + ": " + file.url.lastPathComponent
        case .back:
            if case .scriptActions = screen { "Back to scripts" } else { option.title }
        default: option.title
        }
    }

    @ViewBuilder private func focusRing(_ option: WheelOption) -> some View {
        if navigation.visibleFocus == option {
            RoundedRectangle(cornerRadius: 5)
                .stroke(preferences.accent.color, lineWidth: 2)
                .padding(-2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var centerLabel: some View {
        if let hovered = tooltip {
            Text(hovered.displayTitle)
                .accessibilityLabel(hovered.title)
                .lineLimit(3)
                .multilineTextAlignment(.center)
                .truncationMode(.middle)
                .frame(maxWidth: 102 * ratio)
                .fixedSize(horizontal: true, vertical: false)
                .font(.system(size: 14 * ratio, weight: .semibold, design: .rounded))
                .padding(.horizontal, 12 * ratio)
                .padding(.vertical, 6 * ratio)
        } else if let screenTitle {
            Text(screenTitle)
                .font(.system(size: 13 * ratio, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 102 * ratio)
                .fixedSize(horizontal: true, vertical: false)
                .padding(9 * ratio)
        }
    }

    private func updateHover(_ option: WheelOption?, inside: Bool = true, screenChanged: Bool = false) {
        guard option != pointerOption || inside != isInside || screenChanged else { return }
        isInside = inside
        pointerOption = option
        // Preserve the last angle while the pointer crosses the empty center.
        guard let hovered, let angle = screen.sectors.first(where: { $0.option == hovered })?.center else { return }
        var next = highlight ?? WheelHighlight(rotation: angle)
        next.move(to: angle)
        highlight = next
    }

    func notifySectorCross(from previous: CGPoint?, to next: WheelOption?) {
        // Hit-test both positions on the current screen so a page change under a still pointer stays silent.
        guard let onSectorCross, navigation.isPresented, let next, let previous,
            let prior = option(at: previous), prior != next else { return }
        onSectorCross()
    }

    private func option(at point: CGPoint) -> WheelOption? {
        let radius = diameter / 2
        return WheelGeometry.option(
            at: point, center: CGPoint(x: radius, y: radius), size: diameter, screen: screen)
    }
}

struct WheelRing: Shape {
    func path(in rect: CGRect) -> Path {
        guard !rect.isEmpty else { return Path() }
        let diameter = min(rect.width, rect.height)
        let inset = diameter * (0.5 - WheelGeometry.innerRadius / WheelGeometry.diameter)
        // Reverse the inner contour to cut a hole without a boolean path operation per frame.
        var ring = Path(ellipseIn: rect)
        let mirror = CGAffineTransform(translationX: 0, y: 2 * rect.midY).scaledBy(x: 1, y: -1)
        ring.addEllipse(in: rect.insetBy(dx: inset, dy: inset), transform: mirror)
        return ring
    }
}

// Move only the outer boundary. The inner arc stays anchored to the ring.
private struct RadialReveal: ViewModifier {
    let innerRadius: CGFloat
    let progress: CGFloat

    func body(content: Content) -> some View {
        content.clipShape(RadialMask(innerRadius: innerRadius, progress: progress))
    }
}

struct RadialMask: Shape {
    let innerRadius: CGFloat
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func radius(in diameter: CGFloat) -> CGFloat {
        let fraction = min(max(progress, 0), 1)
        return innerRadius + (diameter / 2 - innerRadius) * fraction
    }

    func path(in rect: CGRect) -> Path {
        let inset = rect.width / 2 - radius(in: rect.width)
        return Path(ellipseIn: rect.insetBy(dx: inset, dy: inset))
    }
}

private struct WheelSector: Shape {
    let innerRadius: CGFloat
    var degrees: Double

    var animatableData: Double {
        get { degrees }
        set { degrees = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let inset: CGFloat = 4
        var path = Path()
        path.addArc(
            center: center, radius: rect.width / 2 - inset,
            startAngle: .degrees(-90 - degrees / 2), endAngle: .degrees(-90 + degrees / 2), clockwise: false)
        path.addArc(
            center: center, radius: innerRadius + inset,
            startAngle: .degrees(-90 + degrees / 2), endAngle: .degrees(-90 - degrees / 2), clockwise: true)
        path.closeSubpath()
        return path
    }
}
