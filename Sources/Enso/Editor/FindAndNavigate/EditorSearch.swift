import AppKit
import Combine
import Observation

struct EditorSearchOptions: Equatable {
    var matchCase = false
    var wholeWord = false
    var regex = false
    var inSelection = false

    func expression(for query: String) throws -> NSRegularExpression {
        let pattern = regex ? query : NSRegularExpression.escapedPattern(for: query)
        let bounded = wholeWord ? #"(?<!\w)(?:\#(pattern))(?!\w)"# : pattern
        return try NSRegularExpression(pattern: bounded, options: matchCase ? [] : .caseInsensitive)
    }
}

/// Tracks Find and Replace for one editor. The current match is highlighted
/// independently of the text selection so navigating preserves the selection.
@MainActor
@Observable
final class EditorSearch: NSObject {
    private let editor: LuauTextView
    private(set) var isVisible = false
    private(set) var focusRequest = 0
    private(set) var matches: [NSRange] = []
    private(set) var index = 0
    private(set) var patternError: String?
    private(set) var hasSelection = false
    /// The selection captured when Find in Selection was enabled. Edits shift
    /// its bounds, but subsequent caret movements leave it in place.
    private var scope: NSRange?
    private var pending: Task<Void, Never>?
    var isPending: Bool { pending != nil }
    var canNavigate: Bool { isPending || !matches.isEmpty }
    private var expression: NSRegularExpression?
    @ObservationIgnored private var history: [String] = []
    @ObservationIgnored private var historyIndex: Int?
    @ObservationIgnored private var draft = ""
    @ObservationIgnored private var regexResults: [NSTextCheckingResult] = []

    private let preferences: EditorPreferences
    @ObservationIgnored private var findSubscription: AnyCancellable?
    var options: EditorSearchOptions {
        didSet {
            if options.matchCase != oldValue.matchCase || options.wholeWord != oldValue.wholeWord
                || options.regex != oldValue.regex {
                expression = nil
                preferences.saveFindOptions(options)
            }
            if options.inSelection != oldValue.inSelection {
                scope = options.inSelection ? editor.selectedRange() : nil
            }
            refresh(reveal: true)
        }
    }
    var query = "" {
        didSet {
            // The field editor writes its existing text back when it receives focus.
            guard !query.utf8.elementsEqual(oldValue.utf8) else { return }
            if let historyIndex, query != history[historyIndex] { self.historyIndex = nil }
            expression = nil
            scheduleRefresh(reveal: true)
        }
    }
    var replacement = ""
    private(set) var isReplacing = false

    init(editor: LuauTextView, preferences: EditorPreferences) {
        self.preferences = preferences
        options = preferences.findOptions.value
        self.editor = editor
        super.init()
        editor.search = self
        findSubscription = preferences.findOptions.sink { [weak self] saved in
            guard let self else { return }
            var updated = saved
            updated.inSelection = options.inSelection
            if updated != options { options = updated }
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(selectionChanged), name: NSTextView.didChangeSelectionNotification,
            object: editor)
        NotificationCenter.default.addObserver(
            self, selector: #selector(trackEdit), name: NSTextStorage.didProcessEditingNotification,
            object: editor.textStorage)
    }

    @objc private func selectionChanged() {
        guard isVisible else { return }
        hasSelection = editor.selectedRange().length > 0
    }

    // Keep the original search scope through replacements, manual edits and undo.
    @objc private func trackEdit() {
        guard let scope, let storage = editor.textStorage, storage.editedMask.contains(.editedCharacters) else { return }
        let edit = storage.editedRange
        let delta = storage.changeInLength
        let oldEnd = NSMaxRange(edit) - delta
        if oldEnd <= scope.location && edit.location < scope.location {
            self.scope = NSRange(location: scope.location + delta, length: scope.length)
            return
        }
        // Include insertions at the end (such as undoing a deletion), but not edits to the next word.
        let scopeEnd = NSMaxRange(scope)
        guard edit.location < scopeEnd || (edit.location == scopeEnd && oldEnd == scopeEnd) else { return }
        let start = min(scope.location, edit.location)
        let end = max(NSMaxRange(edit), scopeEnd + delta)
        self.scope = NSRange(location: start, length: end - start)
    }

    func show(replacing: Bool = false) {
        isReplacing = replacing
        focusFind()
        guard !isVisible else { return }
        hasSelection = editor.selectedRange().length > 0
        if hasSelection {
            let selected = (editor.string as NSString).substring(with: editor.selectedRange())
            query = options.regex ? NSRegularExpression.escapedPattern(for: selected) : selected
        }
        isVisible = true
        refresh(reveal: true)
    }

    func toggleReplace() {
        show(replacing: !isVisible || !isReplacing)
    }

    func focusFind() {
        focusRequest += 1
    }

    func close() {
        guard isVisible else { return }
        rememberQuery()
        isVisible = false
        options.inSelection = false
        invalidateResults()
        editor.window?.makeFirstResponder(editor)
    }

    private func invalidateResults() {
        pending?.cancel()
        pending = nil
        patternError = nil
        guard !matches.isEmpty else { return }
        regexResults = []
        matches = []
        index = 0
        invalidateHighlights()
    }

    /// Clears stale ranges immediately and waits for typing to pause before searching.
    /// Navigation and replacement force a pending search to run first.
    func scheduleRefresh(reveal: Bool = false) {
        guard isVisible else { return }
        invalidateResults()
        guard !query.isEmpty else { return }
        let deadline = ContinuousClock.now + .milliseconds(100)
        pending = Task { [weak self] in
            do { try await ContinuousClock().sleep(until: deadline) }
            catch { return } // A newer query or edit superseded this one.
            guard !Task.isCancelled else { return }
            self?.refresh(reveal: reveal)
        }
    }

    func refresh(reveal: Bool = false) {
        guard isVisible else { return }
        invalidateResults()
        guard !query.isEmpty else { return }
        let source = editor.string
        let range = scope ?? NSRange(location: 0, length: source.utf16.count)
        guard range.length > 0 || scope == nil else { return }
        do {
            if expression == nil { expression = try options.expression(for: query) }
            guard let expression else { return }
            if options.regex {
                // Preserve original captures and lookaround context for replacement.
                regexResults = expression.matches(in: source, options: .withTransparentBounds, range: range)
                matches = regexResults.map(\.range)
            } else {
                var ranges: [NSRange] = []
                expression.enumerateMatches(in: source, options: .withTransparentBounds, range: range) { result, _, _ in
                    if let result { ranges.append(result.range) }
                }
                matches = ranges
            }
        } catch {
            patternError = error.localizedDescription
            return
        }
        let caret = editor.selectedRange().location
        index = matches.firstIndex { $0.location >= caret } ?? 0
        guard !matches.isEmpty else { return }
        invalidateHighlights()
        if reveal { editor.scrollRangeToVisible(matches[index]) }
    }

    private func rememberQuery() {
        historyIndex = nil
        draft = ""
        guard !query.isEmpty, history.first != query else { return }
        history.removeAll { $0 == query }
        history.insert(query, at: 0)
    }

    func recall(older: Bool) {
        let field = editor.window?.firstResponder as? NSTextView
        guard field?.hasMarkedText() != true else { return }
        let recalled: String
        if older {
            if historyIndex == nil { draft = query }
            let next = historyIndex.map { $0 + 1 } ?? (history.first == query ? 1 : 0)
            guard history.indices.contains(next) else { return }
            historyIndex = next
            recalled = history[next]
        } else if let historyIndex {
            let newest = history.first == draft ? 1 : 0
            self.historyIndex = historyIndex == newest ? nil : historyIndex - 1
            recalled = self.historyIndex.map { history[$0] } ?? draft
        } else {
            return
        }
        // A focused AppKit field editor can retain its own text after a binding changes.
        if let field, field.isFieldEditor {
            field.insertText(recalled, replacementRange: NSRange(location: 0, length: field.string.utf16.count))
        }
        if query != recalled { query = recalled }
    }

    func move(backward: Bool = false) {
        rememberQuery()
        if isPending { refresh() }
        guard !matches.isEmpty else { return }
        reveal((index + (backward ? -1 : 1) + matches.count) % matches.count)
    }

    private func reveal(_ position: Int) {
        index = position
        invalidateHighlights()
        editor.scrollRangeToVisible(matches[index])
    }

    /// Builds a single undoable edit from the original match ranges. Only regex
    /// searches interpret capture references in the replacement text.
    func replace(all: Bool = false) {
        rememberQuery()
        if isPending { refresh() }
        guard let expression, !matches.isEmpty else { return }
        let source = editor.string
        let original = source as NSString
        let ranges = matches
        let targets = all ? ranges.indices : index..<(index + 1)
        let start = ranges[targets.startIndex].location
        var cursor = start
        var text = ""
        for position in targets {
            let match = ranges[position]
            text += original.substring(with: NSRange(location: cursor, length: match.location - cursor))
            text += options.regex
                ? expression.replacementString(for: regexResults[position], in: source, offset: 0, template: replacement)
                : replacement
            cursor = NSMaxRange(match)
        }
        let range = NSRange(location: start, length: cursor - start)
        editor.breakUndoCoalescing()
        editor.insertText(text, replacementRange: range)
        editor.breakUndoCoalescing()
        editor.undoManager?.setActionName(all ? "Replace All" : "Replace")
        if isPending { refresh() }
        guard !matches.isEmpty else { return }
        // AppKit can notify observers before it moves the insertion point.
        let end = range.location + text.utf16.count
        reveal(matches.firstIndex { range.length == 0 ? $0.location > end : $0.location >= end } ?? 0)
    }

    func invalidateHighlights() {
        editor.setNeedsDisplay(editor.visibleRect)
        editor.enclosingScrollView?.verticalRulerView?.needsDisplay = true
    }

    var currentMatch: NSRange? { matches.indices.contains(index) ? matches[index] : nil }

    /// Matches are sorted and nonoverlapping. Count a zero-width result at its
    /// insertion point for ruler dots, even though it has no background to paint.
    func firstMatch(overlapping range: NSRange) -> Int? {
        guard range.length > 0 else { return nil }
        let matches = self.matches
        var low = 0
        var high = matches.count
        while low < high {
            let mid = low + (high - low) / 2
            let match = matches[mid]
            if match.location + max(1, match.length) <= range.location {
                low = mid + 1
            } else {
                high = mid
            }
        }
        guard low < matches.count, matches[low].location < NSMaxRange(range) else { return nil }
        return low
    }
}
