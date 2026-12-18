import SwiftUI

struct EditorOptions: Codable, Equatable {
    var showLineNumbers = true
    var relativeNumbers = false
    var fontSize = 14.0
    var lineSpacing = 4.0
    var syntaxHighlighting = true
    var tabWidth = 4.0
    var insertSpaces = false
    var autoIndent = true
    // Missing values in older settings keep both behaviors enabled.
    private(set) var storedWrapLongLines: Bool?
    private(set) var storedCloseAfterSaving: Bool?

    var closeAfterSaving: Bool {
        get { storedCloseAfterSaving ?? true }
        set { storedCloseAfterSaving = newValue ? nil : false }
    }

    var wrapLongLines: Bool {
        get { storedWrapLongLines ?? true }
        set { storedWrapLongLines = newValue ? nil : false }
    }

    var codeFont: NSFont { .monospacedSystemFont(ofSize: fontSize, weight: .regular) }
    var indentation: String { String(repeating: " ", count: Int(tabWidth)) }
}

@MainActor
final class EditorPreferences: ObservableObject {
    static let shared = EditorPreferences()
    private static let key = "editorOptions"
    private let defaults: UserDefaults

    @Published var options: EditorOptions {
        didSet {
            do {
                defaults.set(try PropertyListEncoder().encode(options), forKey: Self.key)
            } catch {
                NSLog("Couldn’t save editor settings: %@", error.localizedDescription)
            }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key) {
            do {
                options = try PropertyListDecoder().decode(EditorOptions.self, from: data)
                return
            } catch {
                NSLog("Couldn’t read editor settings: %@", error.localizedDescription)
            }
        }
        options = EditorOptions()
    }

    func reset() {
        options = EditorOptions()
    }
}
