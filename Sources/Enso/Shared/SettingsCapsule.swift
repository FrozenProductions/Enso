import Luminare
import SwiftUI

extension View {
    func settingsCapsule() -> some View {
        luminareSurface(style: .flat)
            .luminareCornerRadius(999)
            .clipShape(.capsule)
            .contentShape(.capsule)
    }
}
