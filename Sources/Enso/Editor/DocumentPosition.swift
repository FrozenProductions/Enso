import AppKit

/// The first visible text fragment can be far from the selection when reading.
struct DocumentPosition {
    let selection: NSRange
    let anchor: Int?
    let offset: CGPoint

    func anchor(in text: NSString) -> Int? {
        guard let anchor, text.length > 0 else { return nil }
        return text.rangeOfComposedCharacterSequence(at: min(anchor, text.length - 1)).location
    }

    func selection(in text: NSString) -> NSRange {
        let start = min(selection.location, text.length)
        let end = start + min(selection.length, text.length - start)
        // External edits can put a saved UTF-16 offset inside a new character.
        guard start < text.length else { return NSRange(location: start, length: 0) }
        if start == end {
            let caret = text.rangeOfComposedCharacterSequence(at: start).location
            return NSRange(location: caret, length: 0)
        }
        return text.rangeOfComposedCharacterSequences(for: NSRange(start..<end))
    }
}

/// Keep only closed files. The active file's position always comes from TextKit.
struct DocumentPositions {
    private static let limit = 50
    private var recent: [(url: URL, position: DocumentPosition)] = []

    mutating func remember(_ position: DocumentPosition, for url: URL) {
        let key = url.standardizedFileURL
        recent.removeAll { $0.url == key }
        recent.append((key, position))
        if recent.count > Self.limit { recent.removeFirst() }
    }

    mutating func take(_ url: URL) -> DocumentPosition? {
        let key = url.standardizedFileURL
        guard let index = recent.firstIndex(where: { $0.url == key }) else { return nil }
        return recent.remove(at: index).position
    }
}

extension LuauTextView {
    var documentPosition: DocumentPosition {
        let origin = enclosingScrollView?.contentView.bounds.origin ?? .zero
        let fallback = DocumentPosition(selection: selectedRange(), anchor: nil, offset: origin)
        guard origin.y > 0, let layout = layoutManager, let container = textContainer else { return fallback }
        let visible = visibleRect.offsetBy(dx: -textContainerOrigin.x, dy: -textContainerOrigin.y)
        let glyphs = layout.glyphRange(forBoundingRect: visible, in: container)
        guard glyphs.length > 0 else { return fallback }
        let top = layout.lineFragmentRect(forGlyphAt: glyphs.location, effectiveRange: nil).minY
        return DocumentPosition(
            selection: selectedRange(), anchor: layout.characterIndexForGlyph(at: glyphs.location),
            offset: CGPoint(x: origin.x, y: origin.y - textContainerOrigin.y - top))
    }

    func restore(_ position: DocumentPosition) {
        guard let storage = textStorage else { return }
        setSelectedRange(position.selection(in: storage.mutableString))
        guard let scroll = enclosingScrollView else { return }
        window?.layoutIfNeeded()
        var origin = storage.length == 0 ? CGPoint.zero : position.offset
        if let layout = layoutManager, let anchor = position.anchor(in: storage.mutableString) {
            layout.ensureLayout(forCharacterRange: NSRange(location: anchor, length: 1))
            let glyph = layout.glyphIndexForCharacter(at: anchor)
            let top = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY
            origin.y += textContainerOrigin.y + top
        }
        let clip = scroll.contentView
        let bounds = CGRect(origin: origin, size: clip.bounds.size)
        clip.scroll(to: clip.constrainBoundsRect(bounds).origin)
        scroll.reflectScrolledClipView(clip)
    }
}
