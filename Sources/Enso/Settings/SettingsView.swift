import Luminare
import SwiftUI

struct SettingsView: View {
    private enum Pane: LuminareTabItem {
        case general, editor, about

        var id: Self { self }
        var title: String {
            switch self {
            case .general: "General"
            case .editor: "Editor"
            case .about: "About"
            }
        }

        private var symbol: String {
            switch self {
            case .general: "gearshape.fill"
            case .editor: "chevron.left.forwardslash.chevron.right"
            case .about: "info.circle.fill"
            }
        }

        private var tint: Color {
            switch self {
            case .general: .green
            case .editor: .blue
            case .about: .gray
            }
        }

        var icon: some View {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(tint.gradient, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.23)))
                .accessibilityHidden(true)
        }
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @StateObject private var login = LoginItem()
    @State private var pane = Pane.general
    @Environment(\.luminareTitleBarHeight) private var titleBarHeight
    @ObservedObject var preferences: Preferences
    @ObservedObject private var shortcuts = ShortcutStore.shared

    var body: some View {
        LuminareView {
            LuminareDividedStack {
                LuminareSidebar {
                    LuminareSidebarSection("Settings", selection: $pane, items: [.general, .editor, .about])
                }
                .frame(width: 210)
                .padding(.top, titleBarHeight)

                detail
            }
        }
        .background {
            let backdrop = (colorScheme == .dark ? Color.black : Color.white).opacity(preferences.glassDimming)
            if #available(macOS 26, *) {
                EnsoGlass(
                    shape: ConcentricRectangle(corners: .concentric(minimum: .fixed(16))), clearBackdrop: backdrop)
            } else {
                EnsoGlass(shape: Rectangle(), clearBackdrop: backdrop)
            }
        }
        .ignoresSafeArea()
        .luminareTint(overridingWith: preferences.accent.color)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            shortcuts.stopRecording()
        }
        .onDisappear { shortcuts.stopRecording() }
    }

    private var detail: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                pane.icon
                Text(pane.title).font(.system(size: 17, weight: .medium))
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(height: titleBarHeight)
            Divider()
            switch pane {
            case .general:
                general.onDisappear { shortcuts.stopRecording() }
            case .editor:
                EditorSettingsView()
            case .about:
                AboutView()
            }
        }
    }

    private var general: some View {
        LuminareForm {
            WheelPreview(size: preferences.size)
            LuminareSection {
                LuminareCompose("Theme") {
                    CapsuleSelector(selection: $preferences.theme, options: AppTheme.allCases) {
                        $0.rawValue.capitalized
                    }
                }
                .help("Auto follows the macOS appearance.")
                LuminareCompose("Accent color") {
                    AccentPicker(selection: $preferences.accent)
                        .padding(.bottom, 14)
                }
                LoginItemRow(login: login)
                LuminareToggle("Start hidden", isOn: $preferences.startHidden)
                    .help("Start Enso without showing the wheel. Press \(shortcuts.current.label) to open it.")
                ShortcutRow()
                LuminareCompose("Open wheel to") {
                    CapsuleSelector(selection: $preferences.wheelStartScreen, options: [.home, .scriptList]) {
                        $0 == .home ? "Home" : "Script list"
                    }
                }
                LuminareToggle("Return to wheel after closing Settings", isOn: $preferences.returnAfterSettings)
                LuminareCompose("Wheel position") {
                    CapsuleSelector(selection: $preferences.wheelPosition, options: [.center, .cursor]) {
                        $0 == .center ? "Screen center" : "Cursor"
                    }
                }
                LuminareSlider(
                    "Wheel size", value: $preferences.size, in: Preferences.sizes,
                    sliderStep: 8, showSliderTicks: false, format: .number, suffix: Text("pt"))
                LuminareSlider(
                    "Glass dimming", value: $preferences.glassDimming, in: 0.2...0.9,
                    sliderStep: 0.01, showSliderTicks: false,
                    format: .percent.precision(.fractionLength(0))
                )
                .disabled(reduceTransparency)
                .help(
                    reduceTransparency
                        ? "Reduce Transparency is enabled in macOS."
                        : "Adjust the backdrop behind the wheel and Settings.")
                LuminareSlider(
                    "Selection opacity", value: $preferences.opacity, in: 0.3...1,
                    sliderStep: 0.01, showSliderTicks: false,
                    format: .percent.precision(.fractionLength(0)))
                LuminareToggle("Show option names in the center", isOn: $preferences.labels)
                LuminareToggle("Enlarge the selected icon", isOn: $preferences.zoom)
                LuminareToggle("Haptic Feedback", isOn: $preferences.hapticFeedback)
                    .help("Feel a tick on a supported trackpad when moving between wheel options.")
                LuminareSlider(
                    "Animation duration", value: $preferences.duration, in: 0...300,
                    sliderStep: 10, showSliderTicks: false, format: .number, suffix: Text("ms"))
            }
            SettingsResetButton(
                title: "Reset General Settings",
                message:
                    "Restore the system theme and accent color, reset wheel and glass settings, set the shortcut to ⌘E and turn off Launch at login. Editor settings will stay the same."
            ) {
                preferences.reset()
                shortcuts.apply(.standard)
                login.setEnabled(false)
            }
        }
        .luminareSliderLayout(.compact)
        .luminareFormSpacing(12)
    }
}

private struct ShortcutRow: View {
    @ObservedObject private var shortcuts = ShortcutStore.shared

    var body: some View {
        let hint = shortcuts.message ?? (shortcuts.recording ? "Press Esc to cancel" : "Keyboard shortcut")
        return LuminareCompose {
            Button {
                shortcuts.record()
            } label: {
                Text(shortcuts.recording ? "Press keys…" : shortcuts.current.label)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .frame(height: 28)
            .settingsCapsule()
            .overlay {
                if shortcuts.recording {
                    Capsule().strokeBorder(.primary.opacity(0.35))
                }
            }
            .luminareTint(overridingWith: .gray)
            .focusEffectDisabled()
            .help(shortcuts.recording ? "Cancel recording" : "Record a keyboard shortcut")
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Toggle Enso")
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(shortcuts.message == nil ? Color.secondary : .red)
                    .lineLimit(1)
                    .help(hint)
            }
        }
        .frame(height: 44)
    }
}

struct WheelPreview: View {
    let size: CGFloat
    private static let scale = 0.39

    var body: some View {
        WheelView(diameter: size * Self.scale, previewOption: .settings)
            .frame(maxWidth: .infinity)
            .frame(height: Preferences.sizes.upperBound * Self.scale)
            .accessibilityHidden(true)
    }
}

private struct CapsuleSelector<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [Value]
    let title: (Value) -> String
    @Namespace private var indicator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) {
                        selection = option
                    }
                } label: {
                    Text(title(option))
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(height: 24)
                        .background {
                            if selection == option {
                                Capsule().fill(.tint.opacity(0.22))
                                    .matchedGeometryEffect(id: "selection", in: indicator)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == option ? .isSelected : [])
            }
        }
        .padding(2)
        .settingsCapsule()
    }
}

extension View {
    func settingsCapsule() -> some View {
        luminareSurface(style: .flat)
            .luminareCornerRadius(999)
            .clipShape(.capsule)
            .contentShape(.capsule)
    }
}
