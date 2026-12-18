import SwiftUI

@MainActor
final class Preferences: ObservableObject {
    static let shared = Preferences()
    static let sizes = 280.0...480.0

    private enum Defaults {
        static let startHidden = false
        static let wheelStartScreen = WheelStartScreen.home
        static let returnAfterSettings = true
        static let wheelPosition = WheelPosition.center
        static let size = Double(WheelGeometry.diameter)
        static let glassDimming = 0.65
        static let opacity = 0.72
        static let labels = true
        static let zoom = true
        static let hapticFeedback = false
        static let duration = 130.0
    }

    @AppStorage var startHidden: Bool
    @AppStorage var returnAfterSettings: Bool
    @AppStorage var wheelStartScreen: WheelStartScreen
    @AppStorage("wheelPosition") var wheelPosition = Defaults.wheelPosition
    @AppStorage("wheelSize") var size = Defaults.size
    @AppStorage("glassDimming") var glassDimming = Defaults.glassDimming
    @AppStorage("selectionOpacity") var opacity = Defaults.opacity
    @AppStorage("showLabels") var labels = Defaults.labels
    @AppStorage("zoomIcons") var zoom = Defaults.zoom
    @AppStorage("wheelHapticFeedback") var hapticFeedback = Defaults.hapticFeedback
    @AppStorage("animationDuration") var duration = Defaults.duration

    init(wheelStartDefaults: UserDefaults? = nil) {
        _startHidden = AppStorage(wrappedValue: Defaults.startHidden, "startHidden", store: wheelStartDefaults)
        _returnAfterSettings = AppStorage(
            wrappedValue: Defaults.returnAfterSettings, "returnAfterSettings", store: wheelStartDefaults)
        _wheelStartScreen = AppStorage(
            wrappedValue: Defaults.wheelStartScreen, "wheelStartScreen", store: wheelStartDefaults)
    }

    func reset() {
        startHidden = Defaults.startHidden
        returnAfterSettings = Defaults.returnAfterSettings
        wheelStartScreen = Defaults.wheelStartScreen
        wheelPosition = Defaults.wheelPosition
        size = Defaults.size
        glassDimming = Defaults.glassDimming
        opacity = Defaults.opacity
        labels = Defaults.labels
        zoom = Defaults.zoom
        hapticFeedback = Defaults.hapticFeedback
        duration = Defaults.duration
    }
}
