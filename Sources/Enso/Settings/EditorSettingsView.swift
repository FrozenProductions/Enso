import Luminare
import SwiftUI

struct EditorSettingsView: View {
    @Bindable private var preferences = EditorPreferences.shared
    @State private var fontFamilies: [String?] = [nil]
    @State private var preview: LuauTextView = {
        let editor = LuauTextView(frame: .zero)
        editor.configure()
        editor.load(
            "local function greet(name)\n\tlocal text = \"Hello, \" .. name .. \"! Welcome to your script editor.\"\n\treturn text\nend")
        editor.isEditable = false
        editor.setSelectedRange(NSRange(location: (editor.string as NSString).range(of: "return").location, length: 0))
        return editor
    }()

    private var selectedFont: Binding<String?> {
        Binding(
            get: { preferences.options.fontFamily.flatMap { fontFamilies.contains($0) ? $0 : nil } },
            set: { preferences.options.fontFamily = $0 })
    }

    var body: some View {
        LuminareForm {
            EditorScrollView(editor: preview, options: preferences.options)
                .frame(height: 148)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.1)))
                .accessibilityLabel("Editor preview")
            LuminareSection {
                LuminarePickerMenu("Font", selection: selectedFont, items: fontFamilies) { family in
                    Text(family ?? "System Mono")
                }
                .onAppear { fontFamilies = [nil] + preferences.options.availableFontFamilies }
                LuminareSlider(
                    "Font size", value: $preferences.options.fontSize, in: 10...24,
                    sliderStep: 1, showSliderTicks: false, format: .number, suffix: Text("pt"))
                LuminareSlider(
                    "Line spacing", value: $preferences.options.lineSpacing, in: 0...12,
                    sliderStep: 1, showSliderTicks: false, format: .number, suffix: Text("pt"))
                LuminareToggle("Syntax highlighting", isOn: $preferences.options.syntaxHighlighting)
                LuminarePickerMenu("Syntax theme", selection: $preferences.options.syntaxTheme, items: SyntaxTheme.allCases) {
                    Text($0.title)
                }
                .disabled(!preferences.options.syntaxHighlighting)
                LuminareCompose("Cursor style") {
                    CapsuleSelector(selection: $preferences.options.cursorStyle, options: CursorStyle.allCases) {
                        $0.rawValue.capitalized
                    }
                }
                LuminareToggle("Wrap long lines", isOn: $preferences.options.wrapLongLines)
                    .help("Fit long lines to the editor width. Turn off to scroll horizontally.")
                LuminareToggle("Show line numbers", isOn: $preferences.options.showLineNumbers)
                LuminareToggle("Relative line numbers", isOn: $preferences.options.relativeNumbers)
                    .disabled(!preferences.options.showLineNumbers)
                    .help("Keep the current line number and show the distance to other lines.")
            }
            LuminareSection {
                LuminareSlider(
                    "Tab width", value: $preferences.options.tabWidth, in: 1...8,
                    sliderStep: 1, showSliderTicks: false, format: .number)
                LuminareToggle("Insert spaces instead of tabs", isOn: $preferences.options.insertSpaces)
                LuminareToggle("Auto-indent new lines", isOn: $preferences.options.autoIndent)
            } header: {
                Text("Indentation").fontWeight(.semibold)
            } footer: {
                EmptyView()
            }
            LuminareSection {
                LuminareToggle("Close editor after saving", isOn: $preferences.options.closeAfterSaving)
                    .help("Close the editor after you press ⌘S or click Save.")
            }
            SettingsResetButton(
                title: "Reset Editor Settings",
                message:
                    "Restore all editor settings to their defaults. Your scripts and other settings will stay the same.",
                action: preferences.reset)
        }
        .luminareSliderLayout(.compact)
        .luminareFormSpacing(12)
        .onDisappear { preferences.flush() }
    }
}
