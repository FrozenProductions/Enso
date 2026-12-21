import AppKit

@MainActor
final class LuauTextView: NSTextView {

    private static let palette = Dictionary(uniqueKeysWithValues: LuauLexer.Token.Kind.allCases.map { ($0, $0.color) })

    private(set) var options = EditorOptions()
    private var highlighting = LuauHighlighting()
    private var pendingEdit: LuauHighlighting.Edit?
    var lineStarts: LuauLineIndex { highlighting.starts }
    weak var search: EditorSearch?
    var onEdit: (() -> Void)?

    /// Returns a safe starting point for scanning up to the caret. With syntax
    /// highlighting off, only the start of the document has a known lexer state.
    func lexerCheckpoint(at offset: Int) -> (start: Int, state: LuauLexer.State) {
        guard options.syntaxHighlighting else { return (0, LuauLexer.State()) }
        return highlighting.checkpoint(at: offset)
    }

    /// Replaces the document and resets selection, scroll position and undo history.
    /// Use for document switches, since undo cannot recover the previous buffer.
    func load(_ text: String) {
        breakUndoCoalescing()
        string = text
        // TextKit can register undo operations on its own helper objects.
        undoManager?.removeAllActions()
        setSelectedRange(NSRange(location: 0, length: 0))
        scrollToBeginningOfDocument(nil)
        highlight()
    }

    func configure() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(recordEdit), name: NSTextStorage.didProcessEditingNotification,
            object: textStorage)
        isRichText = false
        usesRuler = false
        importsGraphics = false
        allowsUndo = true
        drawsBackground = false
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isContinuousSpellCheckingEnabled = false
        isGrammarCheckingEnabled = false
        isAutomaticLinkDetectionEnabled = false
        isAutomaticDataDetectionEnabled = false
        isAutomaticTextCompletionEnabled = false
        isHorizontallyResizable = false
        isVerticallyResizable = true
        autoresizingMask = [.width]
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textContainer?.widthTracksTextView = true
        textContainerInset = NSSize(width: 4, height: 16)

        textColor = .labelColor
        insertionPointColor = .controlAccentColor
        setAccessibilityLabel("Luau editor")
        applyTypography()
    }

    func apply(_ newOptions: EditorOptions) {
        guard newOptions != options else { return }
        let previous = options
        options = newOptions
        if !options.hasSameTypography(as: previous) { applyTypography() }
        if let scroll = enclosingScrollView, scroll.hasHorizontalScroller == options.wrapLongLines {
            scroll.hasHorizontalScroller = !options.wrapLongLines
        }
        if previous.wrapLongLines != options.wrapLongLines { applyLineWrapping() }
        if previous.syntaxHighlighting != options.syntaxHighlighting { highlight() }
    }

    private func applyLineWrapping() {
        guard let container = textContainer else { return }
        let wraps = options.wrapLongLines
        let scroll = enclosingScrollView
        isHorizontallyResizable = !wraps
        autoresizingMask = wraps ? [.width] : []
        container.widthTracksTextView = false
        if wraps, let scroll {
            setFrameSize(NSSize(width: scroll.contentView.bounds.width, height: frame.height))
        }
        container.containerSize.width = wraps
            ? max(0, bounds.width - 2 * textContainerInset.width)
            : CGFloat.greatestFiniteMagnitude
        container.widthTracksTextView = wraps
        if !wraps { sizeToFit() }
        scroll?.verticalRulerView?.needsDisplay = true
    }

    private func applyTypography() {
        let codeFont = options.codeFont
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = options.lineSpacing
        paragraph.tabStops = []
        paragraph.defaultTabInterval = (options.indentation as NSString).size(withAttributes: [.font: codeFont]).width
        defaultParagraphStyle = paragraph
        let attributes: [NSAttributedString.Key: Any] = [
            .font: codeFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph,
        ]
        if let storage = textStorage {
            storage.addAttributes(attributes, range: NSRange(location: 0, length: storage.length))
        }
        typingAttributes = attributes
        needsDisplay = true
    }

    @objc private func recordEdit() {
        guard let storage = textStorage, storage.editedMask.contains(.editedCharacters) else { return }
        // Multiple storage edits before didChangeText can use different coordinate spaces.
        let range = pendingEdit == nil ? storage.editedRange : NSRange(location: 0, length: storage.length)
        pendingEdit = LuauHighlighting.Edit(range: range, delta: (pendingEdit?.delta ?? 0) + storage.changeInLength)
    }

    override func didChangeText() {
        super.didChangeText()
        highlight(edit: pendingEdit)
        onEdit?()
    }

    private func highlight(edit: LuauHighlighting.Edit? = nil) {
        pendingEdit = nil
        guard let storage = textStorage else { return }
        let update = highlighting.update(storage.mutableString, edit: edit, enabled: options.syntaxHighlighting)
        (enclosingScrollView?.verticalRulerView as? LineNumberRuler)?.linesChanged()
        // Display-only attributes keep syntax colors out of the undo stack and clipboard.
        guard let layout = layoutManager, update.range.length > 0 else { return }
        if edit == nil {
            layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: update.range)
        } else if !options.syntaxHighlighting {
            return
        }

        // TextKit carries temporary attributes forward across edits. Keep
        // matching runs and clear stale colors only in gaps between tokens.
        func matches(_ color: NSColor?, in range: NSRange) -> Bool {
            var run = NSRange()
            let existing = layout.temporaryAttribute(
                .foregroundColor, atCharacterIndex: range.location, effectiveRange: &run) as? NSColor
            return existing == color && NSMaxRange(run) >= NSMaxRange(range)
        }

        var cursor = update.range.location
        func clearGap(to end: Int) {
            guard edit != nil, cursor < end else { return }
            let gap = NSRange(cursor..<end)
            if !matches(nil, in: gap) {
                layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: gap)
            }
        }
        for token in update.tokens {
            clearGap(to: token.range.location)
            let color = Self.palette[token.kind] ?? NSColor.labelColor
            if edit == nil || !matches(color, in: token.range) {
                layout.addTemporaryAttribute(.foregroundColor, value: color, forCharacterRange: token.range)
            }
            cursor = NSMaxRange(token.range)
        }
        clearGap(to: NSMaxRange(update.range))
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.isDisjoint(with: [.command, .control]),
            let key = event.characters, handleDelimiter(key)
        { return }
        super.keyDown(with: event)
    }

    override func deleteBackward(_ sender: Any?) {
        if deleteEmptyPair() { return }
        super.deleteBackward(sender)
    }

    override func insertTab(_ sender: Any?) {
        guard options.insertSpaces else { return super.insertTab(sender) }
        insertText(options.indentation, replacementRange: selectedRange())
    }

    override func insertNewline(_ sender: Any?) {
        guard options.autoIndent else { return super.insertNewline(sender) }
        let source = string as NSString
        let selection = selectedRange()
        let start = source.lineRange(for: NSRange(location: selection.location, length: 0)).location
        let prefix = source.substring(with: NSRange(location: start, length: selection.location - start))
        let indent = prefix.prefix { $0 == " " || $0 == "\t" }
        insertText("\n" + indent, replacementRange: selection)
    }
}

extension LuauLexer.Token.Kind {
    fileprivate var color: NSColor {
        switch self {
        case .keyword: Self.tint(dark: 0xD4B5F8, light: 0x765198)
        case .number, .literal: Self.tint(dark: 0xEAC8A1, light: 0x915723)
        case .string: Self.tint(dark: 0xADD7BE, light: 0x347351)
        case .comment: .secondaryLabelColor
        case .type: Self.tint(dark: 0x99D4DA, light: 0x256B78)
        case .function: Self.tint(dark: 0xABC9F5, light: 0x40669F)
        case .builtin: Self.tint(dark: 0xE9B7CA, light: 0x974D70)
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
