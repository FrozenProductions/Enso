import Luminare
import SwiftUI

struct GeneralSettingsView: View {
    @ObservedObject var preferences: Preferences

    let resetAll: () -> Void

    var body: some View {
        LuminareForm {
            WheelPreview(size: preferences.size)
            LuminareSection {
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
                    "Wheel size", value: $preferences.size, in: WheelMetrics.sizes,
                    sliderStep: 8, showSliderTicks: false, format: .number, suffix: Text("pt"))
            }
            LuminareSection {
                LuminareToggle("Show option names in the center", isOn: $preferences.labels)
                LuminareToggle("Enlarge the selected icon", isOn: $preferences.zoom)
                LuminareToggle("Haptic Feedback", isOn: $preferences.hapticFeedback)
                    .help("Feel a tick on a supported trackpad when moving between wheel options.")
                LuminareToggle("Disable all animations", isOn: $preferences.disableAnimations)
                LuminareSlider(
                    "Animation duration", value: $preferences.duration, in: 0...300,
                    sliderStep: 10, showSliderTicks: false, format: .number, suffix: Text("ms"))
                .disabled(preferences.disableAnimations)
                LuminareToggle("Instant keyboard focus", isOn: $preferences.instantKeyboardFocus)
                    .disabled(preferences.disableAnimations)
                    .help("Skip the wheel selection animation when using Tab or Shift-Tab.")
            }
            HStack(spacing: 8) {
                SettingsResetButton(
                    title: "Reset General Settings",
                    message: "Restore the wheel’s position, size, labels, zoom, feedback and animation defaults. Open at Home and return to the wheel after closing Settings.",
                    action: preferences.resetGeneral)
                SettingsResetButton(
                    title: "Reset All Settings",
                    message: "Restore every pane, including Find options, ⌘E, startup and software updates. Your scripts will stay the same.",
                    action: resetAll)
            }
            .fixedSize(horizontal: true, vertical: false)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .luminareSliderLayout(.compact)
        .luminareFormSpacing(12)
    }
}

private struct WheelPreview: View {
    let size: CGFloat
    private static let scale = 0.39

    var body: some View {
        WheelView(diameter: size * Self.scale, previewOption: .settings)
            .frame(maxWidth: .infinity)
            .frame(height: WheelMetrics.sizes.upperBound * Self.scale)
            .accessibilityHidden(true)
    }
}
