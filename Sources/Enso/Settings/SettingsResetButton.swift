import Luminare
import SwiftUI

struct SettingsResetButton: View {
    let title: String
    let message: String
    let action: () -> Void
    @State private var confirming = false

    var body: some View {
        HStack {
            Spacer(minLength: 0)
            Button {
                confirming = true
            } label: {
                Text(title + "…").padding(.horizontal, 12)
            }
            .buttonStyle(.luminare)
            .luminareMinHeight(26)
            .luminareRoundingBehavior(top: true, bottom: true)
            .fixedSize()
            .padding(2)
            .settingsCapsule()
        }
        .alert(title + "?", isPresented: $confirming) {
            Button("Cancel", role: .cancel) {}
            Button("Reset", role: .destructive, action: action)
        } message: {
            Text(message)
        }
    }
}
