import Combine
import SwiftUI

/// Editor settings stored as a single property list. New fields need a decoding
/// fallback for older saves or the entire set of options will reset.
struct EditorOptions: Codable, Equatable {
    var showLineNumbers = true
    var relativeNumbers = false
    var fontFamily: String?
    var fontSize = 14.0
    var lineSpacing = 4.0
    var syntaxHighlighting = true
    private(set) var storedSyntaxTheme: SyntaxTheme?
    private(set) var storedCursorStyle: CursorStyle?
    var tabWidth = 4.0
    var insertSpaces = false
    var autoIndent = true
    // Missing values in older settings keep both behaviors enabled.
    private(set) var storedWrapLongLines: Bool?
    private(set) var storedCloseAfterSaving: Bool?

    var syntaxTheme: SyntaxTheme {
        get { storedSyntaxTheme ?? .standard }
        set { storedSyntaxTheme = newValue == .standard ? nil : newValue }
    }

    var cursorStyle: CursorStyle {
        get { storedCursorStyle ?? .line }
        set { storedCursorStyle = newValue == .line ? nil : newValue }
    }

    var closeAfterSaving: Bool {
        get { storedCloseAfterSaving ?? true }
        set { storedCloseAfterSaving = newValue ? nil : false }
    }

    var wrapLongLines: Bool {
        get { storedWrapLongLines ?? true }
        set { storedWrapLongLines = newValue ? nil : false }
    }

    func hasSameTypography(as other: EditorOptions) -> Bool {
        fontFamily == other.fontFamily && fontSize == other.fontSize
            && lineSpacing == other.lineSpacing && tabWidth == other.tabWidth
    }

    @MainActor private func monospacedFont(family: String) -> NSFont? {
        guard let font = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: fontSize),
              font.isFixedPitch else { return nil }
        return font
    }

    @MainActor var availableFontFamilies: [String] {
        NSFontManager.shared.availableFontFamilies
            .filter { monospacedFont(family: $0) != nil }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    @MainActor var codeFont: NSFont {
        fontFamily.flatMap { monospacedFont(family: $0) }
            ?? .monospacedSystemFont(ofSize: fontSize, weight: .regular)
    }

    var indentation: String { String(repeating: " ", count: Int(tabWidth)) }
}

@MainActor
@Observable
final class EditorPreferences {
    static let shared = EditorPreferences()
    private static let sliderDelay: Duration = .milliseconds(150)
    private let defaults: UserDefaults
    let findOptions: CurrentValueSubject<EditorSearchOptions, Never>

    func saveFindOptions(_ options: EditorSearchOptions) {
        // A selection belongs to one document and cannot be restored across launches.
        var saved = options
        saved.inSelection = false
        guard saved != findOptions.value else { return }
        defaults.set(saved.matchCase, forKey: AppPreferenceKey.findMatchCase.rawValue)
        defaults.set(saved.wholeWord, forKey: AppPreferenceKey.findWholeWord.rawValue)
        defaults.set(saved.regex, forKey: AppPreferenceKey.findRegex.rawValue)
        findOptions.send(saved)
    }

    @ObservationIgnored private var pendingSave: Task<Void, Never>?

    // The small settings preview follows every tick. Open documents observe
    // only the settled value so a drag doesn't repeatedly restyle the buffer.
    private(set) var documentOptions: EditorOptions
    var options: EditorOptions {
        didSet {
            guard options != oldValue else { return }
            if options.fontSize == oldValue.fontSize && options.lineSpacing == oldValue.lineSpacing
                && options.tabWidth == oldValue.tabWidth {
                flush()
                return
            }
            pendingSave?.cancel()
            pendingSave = Task { [weak self] in
                do { try await Task.sleep(for: Self.sliderDelay) }
                catch { return } // Superseded by another tick or an explicit flush.
                guard !Task.isCancelled else { return }
                self?.flush()
            }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        findOptions = CurrentValueSubject(EditorSearchOptions(
            matchCase: defaults.bool(forKey: AppPreferenceKey.findMatchCase.rawValue),
            wholeWord: defaults.bool(forKey: AppPreferenceKey.findWholeWord.rawValue),
            regex: defaults.bool(forKey: AppPreferenceKey.findRegex.rawValue)))
        var restored = EditorOptions()
        if let data = defaults.data(forKey: AppPreferenceKey.editorOptions.rawValue) {
            do {
                restored = try PropertyListDecoder().decode(EditorOptions.self, from: data)
            } catch {
                NSLog("Couldn’t read editor settings: %@", error.localizedDescription)
            }
        }
        options = restored
        documentOptions = restored
    }

    func flush() {
        pendingSave?.cancel()
        pendingSave = nil
        guard documentOptions != options else { return }
        documentOptions = options
        do {
            defaults.set(try PropertyListEncoder().encode(options), forKey: AppPreferenceKey.editorOptions.rawValue)
        } catch {
            NSLog("Couldn’t save editor settings: %@", error.localizedDescription)
        }
    }

    func reset() {
        saveFindOptions(EditorSearchOptions())
        options = EditorOptions()
        flush()
    }
}
