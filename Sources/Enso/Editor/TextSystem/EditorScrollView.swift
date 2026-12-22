import Luminare
import SwiftUI

struct EditorScrollView: NSViewRepresentable {
    let editor: LuauTextView
    let options: EditorOptions
    @Environment(\.luminareTintColor) private var accent

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.clipsToBounds = true
        scroll.contentView.clipsToBounds = true
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = !options.wrapLongLines
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        editor.frame = scroll.contentView.bounds
        scroll.documentView = editor
        let ruler = LineNumberRuler(scrollView: scroll, orientation: .verticalRuler)
        ruler.clipsToBounds = true
        ruler.configure(for: editor)
        ruler.apply(options)
        scroll.verticalRulerView = ruler
        scroll.hasVerticalRuler = true
        scroll.hasHorizontalRuler = false
        scroll.rulersVisible = options.showLineNumbers
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let color = NSColor(accent)
        if editor.insertionPointColor != color {
            editor.insertionPointColor = color
            editor.search?.invalidateHighlights()
        }
        guard editor.options != options else { return }
        editor.apply(options)
        if scroll.rulersVisible != options.showLineNumbers { scroll.rulersVisible = options.showLineNumbers }
        (scroll.verticalRulerView as? LineNumberRuler)?.apply(options)
    }
}
