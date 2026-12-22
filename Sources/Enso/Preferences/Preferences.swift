import SwiftUI

enum AppTheme: String, CaseIterable {
    case auto, light, dark

    var appearance: NSAppearance? {
        switch self {
        case .auto: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

@MainActor
final class Preferences: ObservableObject {
    static let shared = Preferences()

    private enum Defaults {
        static let theme = AppTheme.auto
        static let accent = AppAccent.system
        static let startHidden = false
        static let wheelStartScreen = WheelStartScreen.home
        static let returnAfterSettings = true
        static let wheelPosition = WheelPosition.center
        static let size = Double(WheelMetrics.diameter)
        static let glassDimming = 0.65
        static let opacity = 0.72
        static let highlightIntensity = 0.52
        static let labels = true
        static let zoom = true
        static let hapticFeedback = false
        static let instantKeyboardFocus = false
        static let disableAnimations = false
        static let duration = 130.0
    }

    @AppStorage var accent: AppAccent
    @AppStorage var theme: AppTheme {
        didSet { NSApplication.shared.appearance = theme.appearance }
    }
    @AppStorage var startHidden: Bool
    @AppStorage var returnAfterSettings: Bool
    @AppStorage var wheelStartScreen: WheelStartScreen
    @AppStorage var wheelPosition: WheelPosition
    @AppStorage var size: Double
    @AppStorage var glassDimming: Double
    @AppStorage var opacity: Double
    @AppStorage var highlightIntensity: Double
    @AppStorage var labels: Bool
    @AppStorage var zoom: Bool
    @AppStorage var hapticFeedback: Bool
    @AppStorage var instantKeyboardFocus: Bool
    @AppStorage var disableAnimations: Bool
    @AppStorage var duration: Double

    init(defaults: UserDefaults? = nil) {
        _accent = AppStorage(
            wrappedValue: Defaults.accent, AppPreferenceKey.appAccent.rawValue, store: defaults)
        _theme = AppStorage(
            wrappedValue: Defaults.theme, AppPreferenceKey.appTheme.rawValue, store: defaults)
        _startHidden = AppStorage(
            wrappedValue: Defaults.startHidden, AppPreferenceKey.startHidden.rawValue, store: defaults)
        _returnAfterSettings = AppStorage(
            wrappedValue: Defaults.returnAfterSettings, AppPreferenceKey.returnAfterSettings.rawValue, store: defaults)
        _wheelStartScreen = AppStorage(
            wrappedValue: Defaults.wheelStartScreen, AppPreferenceKey.wheelStartScreen.rawValue, store: defaults)
        _wheelPosition = AppStorage(
            wrappedValue: Defaults.wheelPosition, AppPreferenceKey.wheelPosition.rawValue, store: defaults)
        _size = AppStorage(
            wrappedValue: Defaults.size, AppPreferenceKey.wheelSize.rawValue, store: defaults)
        _glassDimming = AppStorage(
            wrappedValue: Defaults.glassDimming, AppPreferenceKey.glassDimming.rawValue, store: defaults)
        _opacity = AppStorage(
            wrappedValue: Defaults.opacity, AppPreferenceKey.selectionOpacity.rawValue, store: defaults)
        _highlightIntensity = AppStorage(
            wrappedValue: Defaults.highlightIntensity, AppPreferenceKey.highlightIntensity.rawValue, store: defaults)
        _labels = AppStorage(
            wrappedValue: Defaults.labels, AppPreferenceKey.showLabels.rawValue, store: defaults)
        _zoom = AppStorage(
            wrappedValue: Defaults.zoom, AppPreferenceKey.zoomIcons.rawValue, store: defaults)
        _hapticFeedback = AppStorage(
            wrappedValue: Defaults.hapticFeedback, AppPreferenceKey.wheelHapticFeedback.rawValue, store: defaults)
        _instantKeyboardFocus = AppStorage(
            wrappedValue: Defaults.instantKeyboardFocus, AppPreferenceKey.instantKeyboardFocus.rawValue, store: defaults)
        _disableAnimations = AppStorage(
            wrappedValue: Defaults.disableAnimations, AppPreferenceKey.disableAnimations.rawValue, store: defaults)
        _duration = AppStorage(
            wrappedValue: Defaults.duration, AppPreferenceKey.animationDuration.rawValue, store: defaults)
    }

    func resetAppearance() {
        theme = Defaults.theme
        accent = Defaults.accent
        glassDimming = Defaults.glassDimming
        opacity = Defaults.opacity
        highlightIntensity = Defaults.highlightIntensity
    }

    func resetStartup() {
        startHidden = Defaults.startHidden
    }

    func resetGeneral() {
        returnAfterSettings = Defaults.returnAfterSettings
        wheelStartScreen = Defaults.wheelStartScreen
        wheelPosition = Defaults.wheelPosition
        size = Defaults.size
        labels = Defaults.labels
        zoom = Defaults.zoom
        hapticFeedback = Defaults.hapticFeedback
        instantKeyboardFocus = Defaults.instantKeyboardFocus
        disableAnimations = Defaults.disableAnimations
        duration = Defaults.duration
    }
}
