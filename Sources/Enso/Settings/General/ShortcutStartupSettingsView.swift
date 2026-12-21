import Luminare
import SwiftUI

struct ShortcutStartupSettingsView: View {
    @ObservedObject var preferences: Preferences
    @ObservedObject var shortcuts: ShortcutStore
    let login: LoginItem

    var body: some View {
        LuminareForm {
            LuminareSection {
                ShortcutRow(shortcuts: shortcuts)
            }
            LuminareSection {
                LoginItemRow(login: login)
                LuminareToggle("Start hidden", isOn: $preferences.startHidden)
                    .help("Start Enso without showing the wheel. Press \(shortcuts.current.label) to open it.")
            }
            SettingsResetButton(
                title: "Reset Shortcut & Startup",
                message: "Restore ⌘E as the shortcut and turn off Launch at login and Start hidden."
            ) {
                preferences.resetStartup()
                shortcuts.apply(.standard)
                login.setEnabled(false)
            }
        }
        .luminareFormSpacing(12)
    }
}

private struct ShortcutRow: View {
    @ObservedObject var shortcuts: ShortcutStore

    var body: some View {
        let hint = shortcuts.message ?? (shortcuts.recording ? "Press Esc to cancel" : "Keyboard shortcut")
        return LuminareCompose {
            Button {
                shortcuts.record()
            } label: {
                Text(shortcuts.recording ? "Press keys…" : shortcuts.current.label)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .frame(height: 28)
            .settingsCapsule()
            .overlay {
                if shortcuts.recording {
                    Capsule().strokeBorder(.primary.opacity(0.35))
                }
            }
            .luminareTint(overridingWith: .gray)
            .focusEffectDisabled()
            .help(shortcuts.recording ? "Cancel recording" : "Record a keyboard shortcut")
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Toggle Enso")
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(shortcuts.message == nil ? Color.secondary : .red)
                    .lineLimit(1)
                    .help(hint)
            }
        }
        .frame(height: 44)
    }
}
