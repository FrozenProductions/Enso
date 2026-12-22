import SwiftUI

struct WheelView: View {
    private let innerRadius = WheelMetrics.innerRadius
    @ObservedObject private var preferences = Preferences.shared
    var navigation = WheelNavigation()
    var diameter = WheelMetrics.diameter
    private var ratio: CGFloat { diameter / WheelMetrics.diameter }
    private var screen: WheelScreen { navigation.screen }
    /// Supplies a fallback highlight for previews and suppresses live executor monitoring.
    @State private var previewReady = false
    @State private var pointer: CGPoint?
    @State private var lastHighlight: WheelHighlight?
    var previewOption: WheelOption? = nil
    var onActivate: ((WheelOption) -> Void)? = nil
    var onSectorCross: (() -> Void)? = nil
    private func selection(in layout: WheelLayout) -> WheelSlice? {
        if let option = navigation.visibleFocus ?? (pointer == nil ? previewOption : nil) {
            return layout.sectors.first { $0.option == option }
        }
        return pointer.flatMap { layout.slice(at: $0, size: diameter) }
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @EnsoReduceMotion private var reduceMotion

    private var selectionAnimation: Animation? {
        guard !reduceMotion, !(navigation.visibleFocus != nil && preferences.instantKeyboardFocus) else { return nil }
        return .easeOut(duration: preferences.duration / 1000)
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
        let layout = navigation.layout
        let selected = selection(in: layout)
        let tooltip = navigation.reorder == nil && preferences.labels ? selected?.option : nil
        let entrance = WheelEntrance(milliseconds: preferences.duration, reduceMotion: reduceMotion)
        let pose = WheelPose(presented: navigation.isPresented || previewReady)
        let ringDiameter = diameter * pose.progress
        ZStack {
            // Resize the material itself. A transform on its ancestor flattens the desktop backdrop.
            EnsoGlass(shape: WheelRing(), clearBackdrop: backdrop)
                .frame(width: ringDiameter, height: ringDiameter)
            items(for: layout, selected: selected, rotation: pose.rotation)
                .animation(reduceMotion ? nil : .easeInOut(duration: preferences.duration / 1000), value: screen)
                .opacity(pose.progress)
                .scaleEffect(ringDiameter / WheelMetrics.diameter)
            centerLabel(tooltip)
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
                let offset = CGPoint(x: point.x - diameter / 2, y: point.y - diameter / 2)
                guard offset != pointer else { return }
                navigation.showsFocus = false
                notifySectorCross(from: pointer, to: offset)
                pointer = offset
            case .ended:
                pointer = nil
            }
        }
        .onChange(of: navigation.reorder?.pointer) { _, offset in
            if let offset { pointer = offset }
        }
    }

    private func items(for layout: WheelLayout, selected: WheelSlice?, rotation: Angle) -> some View {
        let screen = layout.screen
        let hovered = selected?.option
        return ZStack {
            if let slice = selected {
                // Resolve rotation in the same update as the selected option, including keyboard changes.
                let highlight = WheelHighlight(previous: lastHighlight, angle: slice.center)
                let intensity = preferences.highlightIntensity
                let sector = WheelSector(innerRadius: innerRadius, degrees: slice.width)
                sector.fill(
                    LinearGradient(
                        colors: [
                            preferences.accent.color.opacity(intensity),
                            preferences.accent.color.opacity(intensity * (0.24 / 0.52)),
                        ],
                        startPoint: .top, endPoint: .center)
                )
                .overlay(sector.stroke(.white.opacity(0.55), lineWidth: 1))
                .opacity(preferences.opacity)
                .rotationEffect(.degrees(highlight.rotation))
                .id(highlight.transitionID)
                .onChange(of: highlight.rotation, initial: true) { lastHighlight = highlight }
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
                    let center = CGPoint(x: WheelMetrics.diameter / 2, y: WheelMetrics.diameter / 2)
                    for slice in layout.sectors {
                        let angle = slice.center - slice.width / 2
                        path.move(to: WheelGeometry.point(center: center, angle: angle, radius: innerRadius + 2))
                        path.addLine(to: WheelGeometry.point(center: center, angle: angle,
                                                            radius: WheelMetrics.diameter / 2 - 2))
                    }
                }
                .stroke(.primary.opacity(0.25), lineWidth: 1)
                .rotationEffect(rotation)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            ZStack {
                ForEach(layout.sectors, id: \.option) { slice in
                    let option = slice.option
                    let isHovered = hovered == option
                    let isDragged = navigation.reorder.map { option == .file($0.file) } ?? false
                    Button { onActivate?(option) } label: { option.icon }
                        .buttonStyle(.plain)
                        .disabled(!screen.isEnabled(option))
                        .accessibilityLabel(primaryLabel(option))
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
            .frame(width: WheelMetrics.diameter, height: WheelMetrics.diameter)
            // Orbit the icons while the inverse rotation above keeps each glyph upright.
            .rotationEffect(rotation)
            .id(screen)
            .transition(.scale(scale: screen == .scripts ? 0.72 : 1.15).combined(with: .opacity))
        }
        .frame(width: WheelMetrics.diameter, height: WheelMetrics.diameter)
        .animation(selectionAnimation, value: hovered)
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

    @ViewBuilder private func centerLabel(_ tooltip: WheelOption?) -> some View {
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

    private func notifySectorCross(from previous: CGPoint?, to next: CGPoint) {
        guard let onSectorCross, navigation.isPresented, let previous else { return }
        // Read the previous hit before advancing the cache. A new screen starts with an empty cache.
        let layout = navigation.layout
        let prior = layout.slice(at: previous, size: diameter)
        let current = layout.slice(at: next, size: diameter)
        guard let prior, let current, prior.option != current.option else { return }
        onSectorCross()
    }
}

struct WheelRing: Shape {
    func path(in rect: CGRect) -> Path {
        guard !rect.isEmpty else { return Path() }
        let diameter = min(rect.width, rect.height)
        let radii = WheelGeometry.ringRadii(for: diameter)
        let inset = radii.upperBound - radii.lowerBound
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
