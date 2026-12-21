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
    static let sizes = 280.0...480.0

    private enum Defaults {
        static let theme = AppTheme.auto
        static let accent = AppAccent.system
        static let startHidden = false
        static let wheelStartScreen = WheelStartScreen.home
        static let returnAfterSettings = true
        static let wheelPosition = WheelPosition.center
        static let size = Double(WheelGeometry.diameter)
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

    init(wheelStartDefaults: UserDefaults? = nil) {
        _accent = AppStorage(wrappedValue: Defaults.accent, "appAccent", store: wheelStartDefaults)
        _theme = AppStorage(wrappedValue: Defaults.theme, "appTheme", store: wheelStartDefaults)
        _startHidden = AppStorage(wrappedValue: Defaults.startHidden, "startHidden", store: wheelStartDefaults)
        _returnAfterSettings = AppStorage(
            wrappedValue: Defaults.returnAfterSettings, "returnAfterSettings", store: wheelStartDefaults)
        _wheelStartScreen = AppStorage(
            wrappedValue: Defaults.wheelStartScreen, "wheelStartScreen", store: wheelStartDefaults)
        _wheelPosition = AppStorage(wrappedValue: Defaults.wheelPosition, "wheelPosition", store: wheelStartDefaults)
        _size = AppStorage(wrappedValue: Defaults.size, "wheelSize", store: wheelStartDefaults)
        _glassDimming = AppStorage(wrappedValue: Defaults.glassDimming, "glassDimming", store: wheelStartDefaults)
        _opacity = AppStorage(wrappedValue: Defaults.opacity, "selectionOpacity", store: wheelStartDefaults)
        _highlightIntensity = AppStorage(wrappedValue: Defaults.highlightIntensity, "highlightIntensity", store: wheelStartDefaults)
        _labels = AppStorage(wrappedValue: Defaults.labels, "showLabels", store: wheelStartDefaults)
        _zoom = AppStorage(wrappedValue: Defaults.zoom, "zoomIcons", store: wheelStartDefaults)
        _hapticFeedback = AppStorage(wrappedValue: Defaults.hapticFeedback, "wheelHapticFeedback", store: wheelStartDefaults)
        _instantKeyboardFocus = AppStorage(wrappedValue: Defaults.instantKeyboardFocus, "instantKeyboardFocus", store: wheelStartDefaults)
        _disableAnimations = AppStorage(wrappedValue: Defaults.disableAnimations, "disableAnimations", store: wheelStartDefaults)
        _duration = AppStorage(wrappedValue: Defaults.duration, "animationDuration", store: wheelStartDefaults)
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
