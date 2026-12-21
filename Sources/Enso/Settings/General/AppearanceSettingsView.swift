import Luminare
import SwiftUI

struct AppearanceSettingsView: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ObservedObject var preferences: Preferences

    var body: some View {
        LuminareForm {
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
                LuminareSlider(
                    "Selection highlight intensity", value: $preferences.highlightIntensity, in: 0...1,
                    sliderStep: 0.01, showSliderTicks: false,
                    format: .percent.precision(.fractionLength(0)))
                .help("Adjust the color inside the selected sector without changing its outline.")
            }
            SettingsResetButton(
                title: "Reset Appearance",
                message: "Use the system theme and accent color and restore default glass dimming, selection opacity and highlight intensity.",
                action: preferences.resetAppearance)
        }
        .luminareSliderLayout(.compact)
        .luminareFormSpacing(12)
    }
}
