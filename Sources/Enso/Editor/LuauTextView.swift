import AppKit

@MainActor
final class LuauTextView: NSTextView {

    private static let palette = Dictionary(uniqueKeysWithValues: LuauLexer.Token.Kind.allCases.map { ($0, $0.color) })

    private var options = EditorOptions()
    var onEdit: (() -> Void)?
    var onSave: (() -> Void)?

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
        let previous = options
        options = newOptions
        if previous.fontSize != options.fontSize || previous.lineSpacing != options.lineSpacing
            || previous.tabWidth != options.tabWidth
        {
            applyTypography()
        }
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

    override func didChangeText() {
        super.didChangeText()
        highlight()
        onEdit?()
    }

    private func highlight() {
        let source = string as NSString
        (enclosingScrollView?.verticalRulerView as? LineNumberRuler)?.updateLines(source)
        // Display-only attributes keep syntax colors out of the undo stack and clipboard.
        guard let layout = layoutManager else { return }
        layout.removeTemporaryAttribute(
            .foregroundColor, forCharacterRange: NSRange(location: 0, length: source.length))
        needsDisplay = true
        guard options.syntaxHighlighting else { return }
        var lexer = LuauLexer(string)
        for token in lexer.scan() {
            layout.addTemporaryAttribute(
                .foregroundColor, value: Self.palette[token.kind] ?? NSColor.labelColor, forCharacterRange: token.range)
        }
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

    // Enso has no Edit menu to dispatch these commands.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .control, .option])
        let key = event.charactersIgnoringModifiers?.lowercased()
        if modifiers == [.command, .shift], key == "z" {
            undoManager?.redo()
            return true
        }
        guard modifiers == .command else { return super.performKeyEquivalent(with: event) }
        switch key {
        case "a": selectAll(nil)
        case "c": copy(nil)
        case "x": cut(nil)
        case "v": pasteAsPlainText(nil)
        case "z": undoManager?.undo()
        case "s": onSave?()
        case "w": window?.performClose(nil)
        default: return super.performKeyEquivalent(with: event)
        }
        return true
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
