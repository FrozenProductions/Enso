import AppKit
import Observation

@MainActor
@Observable
final class GoToLine {
    private let editor: LuauTextView
    private(set) var isVisible = false
    private(set) var focusRequest = 0
    private(set) var error: String?
    var query = "" {
        didSet { error = nil }
    }

    init(editor: LuauTextView) {
        self.editor = editor
    }

    func show() {
        query = ""
        isVisible = true
        focus()
    }

    func focus() {
        focusRequest += 1
    }

    func close() {
        guard isVisible else { return }
        isVisible = false
        editor.window?.makeFirstResponder(editor)
    }

    func submit() {
        let parts = query.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count <= 2, let line = positiveNumber(parts[0]),
            let column = positiveNumber(parts.count == 2 ? parts[1] : "1")
        else {
            error = "Enter a line or line:column"
            return
        }

        let source = editor.string as NSString
        let starts = LineNumberRuler.starts(in: source)
        guard line <= starts.count else {
            error = "Last line is \(starts.count)"
            return
        }
        let start = starts[line - 1]
        var end = 0
        source.getLineStart(nil, end: nil, contentsEnd: &end, for: NSRange(location: start, length: 0))
        // Count user-perceived characters, then convert the caret to TextKit's UTF-16 offsets.
        let text = source.substring(with: NSRange(start..<end))
        guard column - 1 <= end - start,
            let index = text.index(text.startIndex, offsetBy: column - 1, limitedBy: text.endIndex)
        else {
            error = "Last column is \(text.count + 1)"
            return
        }
        let caret = NSRange(location: start + index.utf16Offset(in: text), length: 0)
        close()
        editor.setSelectedRange(caret)
        editor.scrollRangeToVisible(caret)
    }

    private func positiveNumber(_ part: Substring) -> Int? {
        let digits = part.trimmingCharacters(in: .whitespaces)
        guard digits.allSatisfy(\.isNumber), let number = Int(digits), number > 0 else { return nil }
        return number
    }
}
