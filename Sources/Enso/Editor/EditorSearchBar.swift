import Luminare
import SwiftUI

struct EditorSearchBar: View {
    @Bindable var search: EditorSearch
    @FocusState private var isFinding: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Find", text: $search.query)
                        .focused($isFinding)
                        .onSubmit { search.move() }
                    if !search.query.isEmpty {
                        Text(search.matches.isEmpty ? "No matches" : "\(search.index + 1) of \(search.matches.count)")
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 30)
                .luminareSurface(style: .flat)
                Button("Previous match", systemImage: "chevron.up") { search.move(backward: true) }
                    .help("Previous match (⇧⌘G)")
                    .disabled(search.matches.isEmpty)
                Button("Next match", systemImage: "chevron.down") { search.move() }
                    .help("Next match (⌘G)")
                    .disabled(search.matches.isEmpty)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(SearchButtonStyle(icon: true))
            HStack(spacing: 6) {
                TextField("Replace with", text: $search.replacement)
                    .onSubmit { search.replace() }
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .luminareSurface(style: .flat)
                Button("Replace") { search.replace() }
                    .frame(width: 70, height: 30)
                    .disabled(search.matches.isEmpty)
                Button("Replace All") { search.replace(all: true) }
                    .frame(width: 86, height: 30)
                    .disabled(search.matches.isEmpty)
            }
            .buttonStyle(SearchButtonStyle(icon: false))
        }
        .textFieldStyle(.plain)
        .autocorrectionDisabled()
        .luminareCornerRadius(8)
        .luminareMinHeight(30)
        .padding(8)
        .frame(width: 354)
        .background {
            shape.fill(.regularMaterial)
                .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        }
        .overlay {
            shape.strokeBorder(.primary.opacity(0.12), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .task(id: search.focusRequest) {
            // Let the floating panel attach to the window before requesting focus.
            await Task.yield()
            guard !Task.isCancelled, search.isVisible else { return }
            isFinding = true
        }
    }
}
