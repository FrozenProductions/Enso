import Luminare
import SwiftUI

struct SearchButtonStyle: ButtonStyle {
    let icon: Bool

    func makeBody(configuration: Configuration) -> some View {
        Content(configuration: configuration, icon: icon)
    }

    private struct Content: View {
        let configuration: Configuration
        let icon: Bool
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.luminareTintColor) private var accent
        @State private var isHovered = false

        var body: some View {
            let active = isEnabled && isHovered
            let pressed = isEnabled && configuration.isPressed
            let shape = RoundedRectangle(cornerRadius: EditorPanel.cornerRadius - EditorPanel.inset, style: .circular)
            configuration.label
                .frame(width: icon ? 30 : nil, height: 30)
                .frame(maxWidth: icon ? nil : .infinity)
                .foregroundStyle(active || pressed ? accent : Color.primary)
                .background(accent.opacity(pressed ? 0.30 : active ? 0.16 : 0), in: shape)
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(shape)
                .onContinuousHover { phase in
                    switch phase {
                    case .active:
                        isHovered = true
                        if isEnabled { NSCursor.pointingHand.set() }
                    case .ended:
                        isHovered = false
                        NSCursor.arrow.set()
                    }
                }
                .onChange(of: isEnabled) {
                    if isHovered { (isEnabled ? NSCursor.pointingHand : .arrow).set() }
                }
                .onDisappear {
                    if isHovered { NSCursor.arrow.set() }
                }
        }
    }
}
