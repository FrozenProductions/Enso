import SwiftUI

struct GoToLineBar: View {
    @Bindable var destination: GoToLine
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("Go to line or line:column", text: $destination.query)
            .focused($isFocused)
            .onSubmit { destination.submit() }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .task(id: destination.focusRequest) {
                await Task.yield()
                guard !Task.isCancelled, destination.isVisible else { return }
                isFocused = true
            }
    }
}
