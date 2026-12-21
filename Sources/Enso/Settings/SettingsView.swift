import Luminare
import SwiftUI

struct SettingsView: View {
    private enum Pane: LuminareTabItem, CaseIterable {
        case general, appearance, shortcutAndStartup, editor, about

        var id: Self { self }
        var title: String {
            switch self {
            case .general: "General"
            case .appearance: "Appearance"
            case .shortcutAndStartup: "Shortcut & Startup"
            case .editor: "Editor"
            case .about: "About"
            }
        }

        private var symbol: String {
            switch self {
            case .general: "gearshape.fill"
            case .appearance: "circle.lefthalf.filled"
            case .shortcutAndStartup: "keyboard.fill"
            case .editor: "chevron.left.forwardslash.chevron.right"
            case .about: "info.circle.fill"
            }
        }

        private var tint: Color {
            switch self {
            case .general: .green
            case .appearance: .indigo
            case .shortcutAndStartup: .orange
            case .editor: .blue
            case .about: .gray
            }
        }

        var icon: some View {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(tint.gradient, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.23)))
                .accessibilityHidden(true)
        }
    }

    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var login = LoginItem()
    @State private var resetFailure: String?
    @State private var pane = Pane.general
    @Environment(\.luminareTitleBarHeight) private var titleBarHeight
    @ObservedObject var preferences: Preferences
    @ObservedObject private var shortcuts = ShortcutStore.shared

    var body: some View {
        LuminareView {
            LuminareDividedStack {
                LuminareSidebar {
                    LuminareSidebarSection("Settings", selection: $pane, items: Pane.allCases)
                }
                .frame(width: 210)
                .padding(.top, titleBarHeight)

                detail
            }
        }
        .background {
            let backdrop = (colorScheme == .dark ? Color.black : Color.white).opacity(preferences.glassDimming)
            if #available(macOS 26, *) {
                EnsoGlass(
                    shape: ConcentricRectangle(corners: .concentric(minimum: .fixed(16))), clearBackdrop: backdrop)
            } else {
                EnsoGlass(shape: Rectangle(), clearBackdrop: backdrop)
            }
        }
        .ignoresSafeArea()
        .disableAnimations(preferences.disableAnimations)
        .luminareTint(overridingWith: preferences.accent.color)
        .alert("Some settings couldn’t be reset", isPresented: Binding(
            get: { resetFailure != nil }, set: { if !$0 { resetFailure = nil } }
        )) {
            Button("OK") { resetFailure = nil }
        } message: {
            Text(resetFailure ?? "")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            shortcuts.stopRecording()
        }
        .onDisappear { shortcuts.stopRecording() }
    }

    private var detail: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                pane.icon
                Text(pane.title).font(.system(size: 17, weight: .medium))
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(height: titleBarHeight)
            Divider()
            switch pane {
            case .general:
                GeneralSettingsView(preferences: preferences) {
                    preferences.resetGeneral()
                    preferences.resetAppearance()
                    preferences.resetStartup()
                    shortcuts.apply(.standard)
                    login.setEnabled(false)
                    EditorPreferences.shared.reset()
                    AppUpdater.shared.reset()
                    let errors = [shortcuts.message, login.errorMessage].compactMap { $0 }
                    if !errors.isEmpty { resetFailure = errors.joined(separator: "\n") }
                }
            case .appearance:
                AppearanceSettingsView(preferences: preferences)
            case .shortcutAndStartup:
                ShortcutStartupSettingsView(preferences: preferences, shortcuts: shortcuts, login: login)
                    .onDisappear { shortcuts.stopRecording() }
            case .editor:
                EditorSettingsView()
            case .about:
                AboutView()
            }
        }
    }
}
