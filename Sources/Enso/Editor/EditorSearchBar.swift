import SwiftUI

struct EditorSearchBar: View {
    @Bindable var search: EditorSearch
    let canAnimate: Bool
    @FocusState private var isFinding: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: EditorPanel.inset) {
                TextField("Find", text: $search.query)
                    .focused($isFinding)
                    .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                        guard press.modifiers.intersection([.command, .option, .shift, .control]).isEmpty
                        else { return .ignored }
                        search.recall(older: press.key == .upArrow)
                        return .handled
                    }
                    .onSubmit { search.move() }
                    .padding(.leading, 10)
                if search.isVisible, let error = search.patternError {
                    Text("Invalid regex")
                        .font(.callout)
                        .foregroundStyle(.red)
                        .fixedSize()
                        .help(error)
                } else if search.isVisible && !search.isPending && !search.query.isEmpty {
                    Text(search.matches.isEmpty ? "No matches" : "\(search.index + 1)/\(search.matches.count)")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize()
                        .padding(.horizontal, 4)
                        .contentTransition(.numericText())
                        .animation(canAnimate ? .easeOut(duration: 0.16) : nil, value: search.index)
                }
                Button("Previous match", systemImage: "arrow.up") { search.move(backward: true) }
                    .help("Previous match (⇧⌘G)")
                    .disabled(!search.canNavigate)
                Button("Next match", systemImage: "arrow.down") { search.move() }
                    .help("Next match (⌘G)")
                    .disabled(!search.canNavigate)
                Button {
                    search.toggleReplace()
                } label: {
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(search.isReplacing ? 180 : 0))
                }
                .help(search.isReplacing ? "Hide Replace (⌥⌘F)" : "Show Replace (⌥⌘F)")
                .accessibilityLabel(search.isReplacing ? "Hide Replace" : "Show Replace")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(SearchButtonStyle(icon: true))
            .frame(height: 30)
            HStack(spacing: EditorPanel.inset) {
                Toggle("Aa", isOn: $search.options.matchCase)
                    .accessibilityLabel("Match case")
                    .help("Match case")
                Toggle("Whole Word", isOn: $search.options.wholeWord)
                    .help("Match complete words only")
                Toggle("Regex", isOn: $search.options.regex)
                    .help("Use regular expressions and $1, $2… in replacements")
                Toggle("In Selection", isOn: $search.options.inSelection)
                    .disabled(!search.hasSelection && !search.options.inSelection)
                    .help("Limit Find and Replace to the selected code")
            }
            .toggleStyle(SearchOptionStyle())
            .font(.callout)
            .padding(.top, EditorPanel.inset)
            if search.isReplacing {
                VStack(spacing: EditorPanel.inset) {
                    Divider().padding(.horizontal, 8)
                    HStack(spacing: EditorPanel.inset) {
                        TextField("Replace with", text: $search.replacement)
                            .onSubmit { search.replace() }
                            .padding(.leading, 10)
                        Button("Replace") { search.replace() }
                            .frame(width: 68)
                            .disabled(!search.canNavigate)
                        Button("All") { search.replace(all: true) }
                            .frame(width: 38)
                            .help("Replace all matches")
                            .accessibilityLabel("Replace All")
                            .disabled(!search.canNavigate)
                    }
                    .buttonStyle(SearchButtonStyle(icon: false))
                }
                .padding(.top, EditorPanel.inset)
                .transition(.opacity.combined(with: .offset(y: -20)))
            }
        }
        .task(id: search.focusRequest) {
            await Task.yield()
            guard !Task.isCancelled, search.isVisible else { return }
            isFinding = true
        }
    }
}
