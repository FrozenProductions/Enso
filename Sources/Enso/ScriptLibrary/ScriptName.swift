import Foundation

struct ScriptName {
    static let fileExtension = "luau"
    static let suffix = "." + fileExtension
    static let untitled = "Untitled"

    let filename: String

    init(_ proposed: String) throws {
        var name = proposed.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.lowercased().hasSuffix(Self.suffix) {
            name.removeLast(Self.suffix.count)
            name = name.trimmingCharacters(in: .whitespaces)
        }
        guard !name.isEmpty, !name.hasPrefix("."), !name.contains("/"), !name.contains(":"),
              name.rangeOfCharacter(from: .controlCharacters) == nil
        else { throw ScriptStore.Failure.invalidName }
        filename = name + Self.suffix
    }

    static func key(_ filename: String) -> String {
        filename.folding(options: .caseInsensitive, locale: nil)
    }

    struct Occupied {
        private let keys: Set<String>

        init(_ entries: [String], excluding current: String? = nil) {
            // Exclude the current spelling before folding so other case variants still collide.
            keys = Set(entries.lazy.filter { $0 != current }.map(ScriptName.key))
        }

        func contains(_ name: ScriptName) -> Bool {
            keys.contains(ScriptName.key(name.filename))
        }

        func availableName() -> String {
            var name = untitled
            var index = 1
            while keys.contains(ScriptName.key(name + suffix)) {
                index += 1
                name = "\(untitled) \(index)"
            }
            return name
        }
    }
}
