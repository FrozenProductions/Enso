import Luminare
import SwiftUI

struct EditorCard: View {
    static let inset: CGFloat = 10
    static let headerHeight: CGFloat = 32
    let workspace: ScriptWorkspace
    @ObservedObject private var general = Preferences.shared
    @State private var notchFrame = CGRect.zero

    private var cardShape: AnyShape {
        if #available(macOS 26, *) {
            AnyShape(ConcentricRectangle(corners: .concentric(minimum: .fixed(6))))
        } else {
            AnyShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }

    var body: some View {
        let shape = cardShape.subtracting(NotchShape(frame: notchFrame))
        VStack(spacing: 0) {
            ScriptNotch(workspace: workspace) { frame in
                notchFrame = frame
                (workspace.window as? ScriptWindow)?.nameButton = frame
            }
            .frame(maxWidth: .infinity)
            .frame(height: Self.headerHeight)
            .coordinateSpace(name: "scriptHeader")
            EditorScrollView(editor: workspace.editor, options: workspace.preferences.documentOptions)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .overlay(alignment: .top) {
                    EditorPanel(workspace: workspace, notchWidth: notchFrame.width)
                }
        }
        .luminareTint(overridingWith: general.accent.color)
        .clipShape(cardShape)
        .background {
            shape.fill(Color(nsColor: .textBackgroundColor))
                .shadow(color: .black.opacity(0.16), radius: 4, y: 1)
        }
        .padding(Self.inset)
        .ignoresSafeArea()
        .disableAnimations(general.disableAnimations)
    }
}
