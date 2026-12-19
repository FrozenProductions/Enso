import AppKit
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
    let code: UInt32
    let modifiers: UInt32
    let label: String

    static let standard = Shortcut(code: UInt32(kVK_ANSI_E), modifiers: UInt32(cmdKey), label: "⌘ E")

    static let modifierKeys: [(NSEvent.ModifierFlags, Int, String)] = [
        (.control, controlKey, "⌃"), (.option, optionKey, "⌥"),
        (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘"),
    ]

    static func capture(_ event: NSEvent) -> Shortcut? {
        let flags = event.modifierFlags
        guard !flags.intersection([.command, .option, .control]).isEmpty,
            let key = event.characters(byApplyingModifiers: [])?.uppercased(),
            key.count == 1, let character = key.first,
            character.isLetter || character.isNumber || character == " "
        else { return nil }

        var mask: UInt32 = 0
        var label = ""
        for (flag, bit, symbol) in modifierKeys where flags.contains(flag) {
            mask |= UInt32(bit)
            label += symbol
        }
        return Shortcut(
            code: UInt32(event.keyCode), modifiers: mask,
            label: label + " " + (key == " " ? "Space" : key))
    }
}
