import Luminare
import SwiftUI

struct GeneralSettingsView: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ObservedObject var preferences: Preferences
    @ObservedObject var shortcuts: ShortcutStore
    let login: LoginItem

    var body: some View {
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
                LuminareToggle("Instant keyboard focus", isOn: $preferences.instantKeyboardFocus)
                    .help("Skip the wheel selection animation when using Tab or Shift-Tab.")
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

private struct WheelPreview: View {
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
