import AppKit

enum SyntaxTheme: String, Codable, CaseIterable {
    case standard, highContrast, colorblindFriendly

    var title: String {
        switch self {
        case .standard: "Default"
        case .highContrast: "High contrast"
        case .colorblindFriendly: "Colorblind-friendly"
        }
    }

    func color(for kind: LuauLexer.Token.Kind) -> NSColor {
        switch self {
        case .standard:
            switch kind {
            case .keyword: Self.tint(dark: 0xD4B5F8, light: 0x765198)
            case .number, .literal: Self.tint(dark: 0xEAC8A1, light: 0x915723)
            case .string: Self.tint(dark: 0xADD7BE, light: 0x347351)
            case .comment: .secondaryLabelColor
            case .type: Self.tint(dark: 0x99D4DA, light: 0x256B78)
            case .function: Self.tint(dark: 0xABC9F5, light: 0x40669F)
            case .builtin: Self.tint(dark: 0xE9B7CA, light: 0x974D70)
            }
        case .highContrast:
            switch kind {
            case .keyword: Self.tint(dark: 0xF5DFFF, light: 0x40006B)
            case .number, .literal: Self.tint(dark: 0xFFE9A8, light: 0x663300)
            case .string: Self.tint(dark: 0xBEFFCB, light: 0x004322)
            case .comment: Self.tint(dark: 0xD5D5DA, light: 0x45454A)
            case .type: Self.tint(dark: 0xAEFFFF, light: 0x004358)
            case .function: Self.tint(dark: 0xD4E5FF, light: 0x002D80)
            case .builtin: Self.tint(dark: 0xFFD4E3, light: 0x720031)
            }
        case .colorblindFriendly:
            // Separate blue and orange by hue and brightness, avoiding red/green pairs.
            switch kind {
            case .keyword: Self.tint(dark: 0x80C7FF, light: 0x004E86)
            case .number, .literal: Self.tint(dark: 0xFFE17A, light: 0x805B00)
            case .string: Self.tint(dark: 0xFFAB64, light: 0x984000)
            case .comment: Self.tint(dark: 0xAEAFB5, light: 0x62636A)
            case .type: Self.tint(dark: 0x76E1DD, light: 0x006864)
            case .function: Self.tint(dark: 0xE2D6FF, light: 0x514392)
            case .builtin: Self.tint(dark: 0xFCA5D7, light: 0x893961)
            }
        }
    }

    private static func tint(dark: Int, light: Int) -> NSColor {
        NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat(rgb >> 16) / 255,
                green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }
    }
}
