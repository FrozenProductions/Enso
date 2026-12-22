/// Raw values are persisted names shared by the settings stores and the Orbit import.
enum AppPreferenceKey: String, CaseIterable {
    case appAccent, appTheme, startHidden, returnAfterSettings
    case wheelStartScreen, wheelPosition, wheelSize, glassDimming, selectionOpacity
    case highlightIntensity, showLabels, zoomIcons, wheelHapticFeedback
    case instantKeyboardFocus, disableAnimations, animationDuration
    case editorOptions, findMatchCase, findWholeWord, findRegex

    /// Only import settings stored before the bundle ID changed in Enso 1.4.
    var wasStoredInOrbit: Bool {
        switch self {
        case .appAccent, .appTheme, .startHidden, .returnAfterSettings,
             .wheelStartScreen, .wheelPosition, .wheelSize, .glassDimming, .selectionOpacity,
             .showLabels, .zoomIcons, .wheelHapticFeedback, .animationDuration, .editorOptions:
            true
        case .highlightIntensity, .instantKeyboardFocus, .disableAnimations,
             .findMatchCase, .findWholeWord, .findRegex:
            false
        }
    }
}
