import Luminare
import SwiftUI

@MainActor
@propertyWrapper
struct EnsoReduceMotion: DynamicProperty {
    @Environment(\.accessibilityReduceMotion) private var system
    @ObservedObject private var preferences = Preferences.shared

    var wrappedValue: Bool { system || preferences.disableAnimations }
}

extension View {
    func disableAnimations(_ disabled: Bool) -> some View {
        transformEnvironment(\.luminareAnimation) { if disabled { $0 = .linear(duration: 0) } }
            .transformEnvironment(\.luminareAnimationFast) { if disabled { $0 = .linear(duration: 0) } }
            .transaction {
                guard disabled else { return }
                $0.animation = nil
                $0.disablesAnimations = true
            }
    }
}
