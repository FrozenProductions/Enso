import Luminare
import SwiftUI

struct WelcomeView: View {
    let tour: WelcomeTour
    let finish: () -> Void
    @ObservedObject private var shortcuts = ShortcutStore.shared
    @ObservedObject private var preferences = Preferences.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    private let diameter: CGFloat = 278

    private var title: String {
        switch tour.step {
        case .shortcut: "Welcome to Enso"
        case .home: "Explore the wheel"
        case .scripts: "Create a script"
        case .editor: tour.hasSavedScript ? "Script saved" : "Make it yours"
        case .saved: "Your script is ready"
        }
    }

    private var instruction: String {
        if let hint = tour.hint { return hint }
        switch tour.step {
        case .shortcut:
            if shortcuts.recording { return "Hold Command, Option or Control and press a letter, number or Space." }
            return "Press these keys to open Enso’s wheel from any app. Press them again to hide it."
        case .home:
            return NSApp.isFullKeyboardAccessEnabled
                ? "Hover over each section to see what it does. Choose Scripts at the top to continue."
                : "Choose Scripts at the top. Click a section or use Tab to explore and Return to select."
        case .scripts:
            return "Choose Create Script at the bottom right. The arrow takes you back to the main wheel."
        case .editor:
            return tour.hasSavedScript
                ? "Your changes are saved on this Mac. Keep editing or open the wheel."
                : "Type a new greeting in the highlighted text. Press ⌘S to name and save your script."
        case .saved:
            return "Find your saved script on the wheel under Scripts → View Scripts."
        }
    }

    var body: some View {
        LuminareView {
            VStack(spacing: 0) {
                progress.frame(height: 48)
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                footer
                    .padding(.horizontal, 24)
                    .frame(height: 68)
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: tour.step)
            .background {
                let tint = scheme == .dark ? Color.black : Color.white
                EnsoGlass(shape: Rectangle(), clearBackdrop: tint.opacity(preferences.glassDimming))
            }
            .ignoresSafeArea()
        }
        .luminareTint(overridingWith: preferences.accent.color)
    }

    private var heading: some View {
        VStack(spacing: 9) {
            Text(title)
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .accessibilityAddTraits(.isHeader)
            Text(instruction)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 40)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 370)
        .id(tour.step)
        .transition(.opacity)
    }

    private var progress: some View {
        let current = min(tour.step.rawValue, WelcomeTour.Step.editor.rawValue)
        return HStack(spacing: 5) {
            ForEach(0...WelcomeTour.Step.editor.rawValue, id: \.self) { index in
                Capsule()
                    .fill(index <= current ? preferences.accent.color : Color.secondary.opacity(0.22))
                    .frame(width: 26, height: 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(current + 1) of 4")
    }

    @ViewBuilder
    private var content: some View {
        switch tour.step {
        case .shortcut:
            shortcutSetup
        case .saved:
            VStack(spacing: 24) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 66, weight: .medium))
                    .foregroundStyle(preferences.accent.color)
                    .accessibilityHidden(true)
                    .transition(reduceMotion ? .identity : .scale.combined(with: .opacity))
                heading
                Label(tour.workspace.name + ".luau", systemImage: "doc.text")
                    .font(.system(.body, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.primary.opacity(0.06), in: Capsule())
                    .frame(maxWidth: 390)
            }
        case .home, .scripts, .editor:
            VStack(spacing: 18) {
                heading.frame(height: 88)
                stage.frame(width: 500, height: 312)
            }
        }
    }

    private var shortcutSetup: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 104, height: 104)
                .accessibilityHidden(true)
            heading.padding(.top, 14)
            ShortcutKeys(shortcut: shortcuts.current, tour: tour, accent: preferences.accent.color)
                .padding(.top, 32)
                .onChange(of: shortcuts.recording) { tour.resetKeys() }
                .transaction { transaction in
                    if shortcuts.recording { transaction.disablesAnimations = true }
                }
            Button {
                shortcuts.record()
            } label: {
                Label(shortcuts.recording ? "Cancel recording" : "Change shortcut",
                      systemImage: shortcuts.recording ? "xmark" : "pencil")
                    .font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .settingsCapsule()
            .padding(.top, 20)
            Text(shortcuts.message ?? (shortcuts.recording ? "Press Esc to cancel" : ""))
                .foregroundStyle(shortcuts.message == nil ? Color.secondary : .red)
                .font(.callout)
                .frame(height: 24)
        }
    }

    private var stage: some View {
        let duration = WheelEntrance(milliseconds: preferences.duration, reduceMotion: reduceMotion).duration
        return ZStack {
            practiceWheel
                .opacity(tour.step == .editor ? 0 : 1)
                .disabled(tour.step == .editor)
                .allowsHitTesting(tour.step != .editor)
                .accessibilityHidden(tour.step == .editor)
            if tour.step == .editor {
                EditorCard(workspace: tour.workspace)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    .transition(.modifier(
                        active: WelcomeMorph(diameter: diameter, progress: 0),
                        identity: WelcomeMorph(diameter: diameter, progress: 1)))
                    .task {
                        await Task.yield()
                        if tour.step == .editor { tour.workspace.focus() }
                    }
            }
        }
        .animation(duration > 0 ? .easeInOut(duration: duration) : nil, value: tour.step == .editor)
    }

    private var practiceWheel: some View {
        WheelView(navigation: tour.navigation, diameter: diameter,
                  previewOption: tour.step == .home ? .scripts : .createScript, onActivate: tour.select)
            .onTapGesture { point in
                let center = CGPoint(x: diameter / 2, y: diameter / 2)
                if let option = WheelGeometry.option(at: point, center: center, size: diameter,
                                                     screen: tour.navigation.screen) {
                    tour.select(option)
                }
            }
            .onExitCommand { tour.toggle() }
    }

    private var primaryTitle: String {
        if let focus = tour.navigation.visibleFocus, tour.step == .home || tour.step == .scripts {
            switch focus {
            case .settings, .roblox, .quit, .viewScripts: return "Preview action"
            default: break
            }
        }
        return switch tour.step {
        case .shortcut: "Show wheel"
        case .home: tour.navigation.visibleFocus?.title ?? "Open Scripts"
        case .scripts: tour.navigation.visibleFocus?.title ?? "Create Script"
        case .editor: tour.hasSavedScript ? "Open wheel" : "Save script…"
        case .saved: "Open wheel"
        }
    }

    private func advance() {
        switch tour.step {
        case .shortcut: tour.toggle()
        case .home: tour.select(tour.navigation.visibleFocus ?? .scripts)
        case .scripts: tour.select(tour.navigation.visibleFocus ?? .createScript)
        case .editor:
            if tour.hasSavedScript { finish() } else { tour.workspace.requestSave() }
        case .saved: finish()
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if !tour.hasSavedScript {
                Button(tour.step == .editor ? "Finish tour" : "Skip tour", action: finish)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if tour.step != .shortcut {
                Button("Back", action: tour.back)
                    .buttonStyle(.luminare)
                    .frame(width: 76, height: 36)
            }
            Button(action: advance) {
                HStack(spacing: 10) {
                    Text(primaryTitle).fontWeight(.medium)
                    if tour.step != .editor {
                        Image(systemName: "return").font(.caption).opacity(0.7)
                    }
                }
            }
            .buttonStyle(.luminare(tinted: true))
            .keyboardShortcut(tour.step == .editor ? nil : .defaultAction)
            .disabled(shortcuts.recording || tour.shortcutTriggered)
            .frame(width: 156, height: 36)
        }
        .luminareMinHeight(36)
        .luminareRoundingBehavior(top: true, bottom: true)
    }
}

private struct WelcomeMorph: ViewModifier, Animatable {
    let diameter: CGFloat
    var progress: CGFloat

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.mask {
            GeometryReader { proxy in
                let bounds = CGRect(origin: .zero, size: proxy.size)
                let ring = CGRect(x: bounds.midX - diameter / 2, y: bounds.midY - diameter / 2,
                                  width: diameter, height: diameter)
                let shape = MorphShape(ring: ring, destination: bounds, progress: progress)
                Path(shape.path).fill(style: FillStyle(eoFill: true))
            }
        }
        .opacity(min(1, progress * 4))
    }
}
