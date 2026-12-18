import SwiftUI

enum AppAccent: String, CaseIterable {
    case system, blue, purple, pink, red, orange, yellow, green, graphite

    var color: Color {
        switch self {
        case .system: Color(nsColor: .controlAccentColor)
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .graphite: .gray
        }
    }
}

struct AccentPicker: View {
    @Binding var selection: AppAccent

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppAccent.allCases, id: \.self) { accent in
                let selected = selection == accent
                let title = accent.rawValue.capitalized
                Button {
                    selection = accent
                } label: {
                    Circle()
                        .fill(swatch(accent))
                        .frame(width: 20, height: 20)
                        .overlay {
                            if selected {
                                Circle().stroke(accent.color, lineWidth: 2.5)
                                    .frame(width: 25, height: 25)
                            }
                        }
                        .frame(width: 33, height: 30)
                        .overlay(alignment: .bottom) {
                            if selected {
                                Text(title)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize()
                                    .offset(y: 14)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(accent == .system ? "Follow the macOS accent color" : title)
            }
        }
        .padding(.horizontal, 7)
    }

    private func swatch(_ accent: AppAccent) -> AnyShapeStyle {
        guard accent == .system else { return AnyShapeStyle(accent.color) }
        return AnyShapeStyle(AngularGradient(
            colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .pink, .red], center: .center))
    }
}
