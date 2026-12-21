import AppKit

final class LineNumberRuler: NSRulerView {
    private static let dotSize: CGFloat = 5
    private static let dotGap: CGFloat = 5
    private static let numberInset: CGFloat = 8
    override var isFlipped: Bool { true }
    private var lineStarts: LuauLineIndex { (clientView as? LuauTextView)?.lineStarts ?? LuauLineIndex() }
    private(set) var matchLines = Set<Int>()
    var currentMatch: Int? { didSet { needsDisplay = true } }
    private var options = EditorOptions()
    private var relative: Bool { options.relativeNumbers }
    private var measuredDigits = 0
    private var numberFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)

    func configure(for editor: LuauTextView) {
        clientView = editor
        NotificationCenter.default.addObserver(
            self, selector: #selector(selectionChanged), name: NSTextView.didChangeSelectionNotification,
            object: editor)
        linesChanged()
        if let search = editor.search, !search.matches.isEmpty {
            setMatches(search.matches)
            currentMatch = search.matches[search.index].location
        }
    }

    @objc private func selectionChanged() {
        if relative { needsDisplay = true }
    }

    func apply(_ options: EditorOptions) {
        let size = max(10, options.fontSize - 2)
        guard relative != options.relativeNumbers || !options.hasSameTypography(as: self.options)
            || self.options.wrapLongLines != options.wrapLongLines else { return }
        self.options = options
        if numberFont.pointSize != size {
            numberFont = .monospacedDigitSystemFont(ofSize: size, weight: .regular)
            measuredDigits = 0
            updateWidth()
        }
        needsDisplay = true
    }

    private func updateWidth() {
        let digits = String(lineStarts.count)
        guard digits.count != measuredDigits else { return }
        measuredDigits = digits.count
        let width = (digits as NSString).size(withAttributes: [.font: numberFont]).width
        let thickness = max(50, ceil(width) + Self.numberInset * 2 + Self.dotGap + Self.dotSize)
        if ruleThickness != thickness { ruleThickness = thickness }
    }

    func setMatches(_ matches: [NSRange]) {
        currentMatch = nil
        matchLines.removeAll(keepingCapacity: true)
        let starts = lineStarts
        for match in matches {
            let first = Self.currentLine(in: starts, offset: match.location)
            let last = Self.currentLine(in: starts, offset: max(match.location, NSMaxRange(match) - 1))
            matchLines.formUnion(first...last)
        }
    }

    func linesChanged() {
        updateWidth()
        needsDisplay = true
    }

    /// Returns the first line index starting at or after the UTF-16 offset, or
    /// `starts.count` if none remains. This skips wrapped continuations at the
    /// top of the viewport.
    nonisolated static func firstLine<Lines: RandomAccessCollection>(in starts: Lines, atOrAfter offset: Int) -> Int
    where Lines.Index == Int, Lines.Element == Int {
        var low = starts.startIndex
        var high = starts.endIndex
        while low < high {
            let middle = low + (high - low) / 2
            if starts[middle] < offset {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low
    }

    /// Returns the zero-based logical line containing the UTF-16 offset.
    nonisolated static func currentLine<Lines: RandomAccessCollection>(in starts: Lines, offset: Int) -> Int
    where Lines.Index == Int, Lines.Element == Int {
        max(starts.startIndex, firstLine(in: starts, atOrAfter: offset + 1) - 1)
    }

    nonisolated static func number(at index: Int, relativeTo current: Int?) -> Int {
        guard let current, current != index else { return index + 1 }
        return abs(index - current)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let editor = clientView as? NSTextView, let layout = editor.layoutManager,
            let container = editor.textContainer, let length = editor.textStorage?.length,
            let clip = scrollView?.contentView
        else { return }

        // Restrict both the glyph query and the actual drawing to the scroll viewport.
        let viewport = convert(clip.bounds, from: clip)
        let gutter = CGRect(x: bounds.minX, y: viewport.minY, width: bounds.width, height: viewport.height)
        let redraw = gutter.intersection(bounds).intersection(dirtyRect)
        guard !redraw.isEmpty else { return }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(rect: redraw).addClip()

        let origin = editor.textContainerOrigin
        var visible = editor.convert(clip.bounds, from: clip).offsetBy(dx: -origin.x, dy: -origin.y)
        // A horizontal scroll must not hide a logical line's first glyph from the gutter.
        visible.origin.x = 0
        visible.size.width = editor.bounds.width
        let glyphs = layout.glyphRange(forBoundingRect: visible, in: container)
        let first = glyphs.length > 0 ? layout.characterIndexForGlyph(at: glyphs.location) : length
        let lineStarts = self.lineStarts
        let activeLine = currentMatch.map { Self.currentLine(in: lineStarts, offset: $0) }
        let current = relative ? Self.currentLine(in: lineStarts, offset: editor.selectedRange().location) : nil
        let digitCenter = layout.defaultBaselineOffset(for: numberFont) - numberFont.capHeight / 2
        var attributes: [NSAttributedString.Key: Any] = [
            .font: numberFont,
            .foregroundColor: NSColor.secondaryLabelColor,
        ]
        for index in Self.firstLine(in: lineStarts, atOrAfter: first)..<lineStarts.count {
            let start = lineStarts[index]
            guard start <= length else { break }
            let rect: NSRect
            if start == length {
                rect = layout.extraLineFragmentRect
            } else {
                let glyph = layout.glyphIndexForCharacter(at: start)
                guard glyph < NSMaxRange(glyphs) else { break }
                rect = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            }
            guard rect.maxY > visible.minY && rect.minY < visible.maxY else { continue }
            let point = convert(CGPoint(x: 0, y: origin.y + rect.minY), from: editor)
            attributes[.foregroundColor] = index == current ? editor.insertionPointColor : NSColor.secondaryLabelColor
            let label = String(Self.number(at: index, relativeTo: current)) as NSString
            let x = bounds.width - Self.numberInset - label.size(withAttributes: attributes).width
            let labelOrigin = CGPoint(x: x, y: point.y + 1)
            label.draw(at: labelOrigin, withAttributes: attributes)
            if matchLines.contains(index) {
                let active = index == activeLine
                editor.insertionPointColor.withAlphaComponent(active ? 1 : 0.45).setFill()
                let dot = CGRect(
                    x: labelOrigin.x - Self.dotGap - Self.dotSize,
                    y: labelOrigin.y + digitCenter - Self.dotSize / 2,
                    width: Self.dotSize, height: Self.dotSize)
                NSBezierPath(ovalIn: dot).fill()
            }
        }
    }
}
