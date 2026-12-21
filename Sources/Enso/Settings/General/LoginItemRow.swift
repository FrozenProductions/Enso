import Luminare
import ServiceManagement
import SwiftUI

struct LoginItemRow: View {
    @ObservedObject var login: LoginItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LuminareToggle(
                "Launch at login",
                isOn: Binding(
                    get: { login.status == .enabled || login.status == .requiresApproval },
                    set: { login.setEnabled($0) }
                ))
            if login.status == .requiresApproval {
                Button("Approve Enso in Login Items…") {
                    SMAppService.openSystemSettingsLoginItems()
                }
                .buttonStyle(.link)
                .padding(.horizontal, 8)
            }
            if let errorMessage = login.errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red).padding(.horizontal, 8)
            }
        }
        .onAppear { login.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login.refresh()
        }
    }
}

@MainActor
final class LoginItem: ObservableObject {
    @Published private(set) var status = SMAppService.mainApp.status
    @Published private(set) var errorMessage: String?

    func refresh() {
        status = SMAppService.mainApp.status
    }

    func setEnabled(_ enabled: Bool) {
        let service = SMAppService.mainApp
        errorMessage = nil
        guard enabled || service.status == .enabled || service.status == .requiresApproval else {
            refresh()
            return
        }
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        status = service.status
    }
}
