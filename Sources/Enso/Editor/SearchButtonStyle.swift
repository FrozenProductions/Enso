import Luminare
import SwiftUI

struct SearchOptionStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            configuration.label
                .fixedSize()
                .padding(.horizontal, 8)
        }
        .buttonStyle(SearchButtonStyle(icon: false, isSelected: configuration.isOn))
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

struct SearchButtonStyle: ButtonStyle {
    let icon: Bool
    var isSelected = false

    func makeBody(configuration: Configuration) -> some View {
        Content(configuration: configuration, icon: icon, isSelected: isSelected)
    }

    private struct Content: View {
        let configuration: Configuration
        let icon: Bool
        let isSelected: Bool
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.luminareTintColor) private var accent
        @State private var isHovered = false

        private var fillOpacity: Double {
            if configuration.isPressed { return 0.38 }
            if isEnabled && isHovered { return isSelected ? 0.30 : 0.16 }
            return isSelected ? 0.20 : 0
        }

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: EditorPanel.cornerRadius - EditorPanel.inset, style: .circular)
            configuration.label
                .frame(width: icon ? 30 : nil, height: 30)
                .frame(maxWidth: icon ? nil : .infinity)
                .foregroundStyle(fillOpacity > 0 ? accent : Color.primary)
                .background(accent.opacity(fillOpacity), in: shape)
                .overlay {
                    if isSelected { shape.strokeBorder(accent.opacity(0.55), lineWidth: 1) }
                }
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
