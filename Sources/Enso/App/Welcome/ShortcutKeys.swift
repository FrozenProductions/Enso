import SwiftUI

struct ShortcutKeys: View {
    let shortcut: Shortcut
    let tour: WelcomeTour
    let accent: Color

    var body: some View {
        HStack(spacing: 12) {
            ForEach(Shortcut.modifierKeys, id: \.2) { flag, mask, symbol in
                if shortcut.modifiers & UInt32(mask) != 0 {
                    Keycap(label: symbol, pressed: tour.shortcutTriggered || tour.modifiers.contains(flag), accent: accent)
                }
            }
            Image(systemName: "plus")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
            Keycap(label: String(shortcut.label.split(separator: " ").last ?? ""),
                   pressed: tour.shortcutTriggered || tour.keyDown, accent: accent)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Wheel shortcut, \(shortcut.label)")
        .onChange(of: shortcut) { tour.resetKeys() }
        .task(id: tour.shortcutTriggered) {
            guard tour.shortcutTriggered else { return }
            do { try await Task.sleep(for: .milliseconds(190)) }
            catch { return }
            if tour.step == .shortcut, tour.shortcutTriggered { tour.toggle() }
        }
    }
}

private struct Keycap: View {
    let label: String
    let pressed: Bool
    let accent: Color
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let dark = scheme == .dark
        let travel: CGFloat = pressed && !reduceMotion ? 5 : 0
        let face = RoundedRectangle(cornerRadius: 15, style: .continuous)
        let base = RoundedRectangle(cornerRadius: 17, style: .continuous)
        let top = Color(white: dark ? 0.32 : 1)
        let bottom = Color(white: dark ? 0.21 : 0.91)

        ZStack {
            base.fill(Color(white: dark ? 0.11 : 0.72))
                .padding(.top, travel)
            face.fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
                .overlay { face.fill(accent.gradient).opacity(pressed ? 0.94 : 0) }
                .overlay {
                    face.strokeBorder(
                        LinearGradient(colors: [.white.opacity(dark ? 0.3 : 1), .white.opacity(0.06)],
                                       startPoint: .top, endPoint: .bottom), lineWidth: 1)
                }
                .overlay {
                    Text(label)
                        .font(.system(size: label == "Space" ? 17 : 26, weight: .medium, design: .rounded))
                        .foregroundStyle(pressed ? Color.white : .primary)
                }
                .padding(.horizontal, 1)
                .padding(.bottom, 6)
                .offset(y: travel)
        }
        .frame(width: label == "Space" ? 102 : 66, height: 66)
        .animation(reduceMotion ? nil : .spring(duration: pressed ? 0.11 : 0.22, bounce: pressed ? 0 : 0.25),
                   value: pressed)
    }
}
