import Luminare
import SwiftUI

struct AboutView: View {
    @ObservedObject private var updater = AppUpdater.shared
    @State private var isShowingChangelog = false
    @State private var failure: String?

    private var version: String {
        guard let release = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else {
            return "Development build"
        }
        return "Version \(release)"
    }

    var body: some View {
        LuminareForm {
            LuminareSection {
                identity
            }
            LuminareSection {
                row("Software Updates", "Check for new versions of Enso") {
                    actionButton("Check for Updates…", tinted: true, action: { updater.check() })
                        .disabled(!updater.canCheck)
                }
                LuminareToggle(
                    "Automatically check for updates",
                    isOn: Binding(get: { updater.checksAutomatically }, set: { updater.setAutomaticChecks($0) }))
                LuminareToggle(
                    "Automatically install updates",
                    isOn: Binding(get: { updater.installsAutomatically }, set: { updater.setAutomaticInstallation($0) }))
                    .disabled(!updater.checksAutomatically)
                row("Changelog", "See what changed in each release") {
                    actionButton("View Changelog") { isShowingChangelog = true }
                }
            }
            LuminareSection {
                row("Script Library", "Luau scripts saved on this Mac") {
                    actionButton("Show in Finder", tinted: true, action: showScripts)
                }
            }
            LuminareSection {
                credit("Sparkle", "Software updates")
                credit("Luminare", "Settings interface")
                credit("Haze", "Variable blur effects")
                credit("SwiftUI Introspect", "Native view access", file: "swiftui-introspect")
                credit("SwiftUI Variadic Views", "View collections", file: "swiftui-variadic-views")
            } header: {
                Text("Open Source Credits").fontWeight(.semibold)
            } footer: {
                EmptyView()
            }
            SettingsResetButton(
                title: "Reset Update Settings",
                message: "Turn on automatic update checks and turn off automatic installation."
            ) {
                updater.setAutomaticInstallation(false)
                updater.setAutomaticChecks(true)
            }
        }
        .luminareFormSpacing(16)
        .luminareModal(isPresented: $isShowingChangelog) {
            ChangelogView(isPresented: $isShowingChangelog)
        }
        .luminareModalStyle(.sheet)
        .luminareModalPresentation(.windowCenter)
        .luminareModalCornerRadius(24)
        .luminareModalClosesOnDefocus()
        .alert(
            "Couldn’t open file or folder",
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
    }

    private var identity: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 82, height: 82)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Enso").font(.system(size: 24, weight: .semibold, design: .rounded))
                Text("Radial launcher and Luau editor")
                Text(version).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
            Spacer()
        }
        .padding(16)
        .background { banner }
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }

    private var banner: some View {
        Canvas { context, size in
            let width = size.width
            let height = size.height
            let ice = Color(red: 0.63, green: 0.84, blue: 1)
            let slate = Color(red: 0.34, green: 0.42, blue: 0.68)
            // Fan out the curves at the trailing edge to keep the text area quiet.
            for index in 0...32 {
                let t = CGFloat(index) / 32
                var path = Path()
                path.move(to: CGPoint(x: 0, y: height * (0.78 + 0.32 * t)))
                path.addCurve(
                    to: CGPoint(x: width, y: height * (0.92 - 1.15 * t)),
                    control1: CGPoint(x: width * 0.45, y: height * (1.42 - 0.52 * t)),
                    control2: CGPoint(x: width * 0.74, y: height * (0.08 + 1.44 * t)))
                context.stroke(
                    path,
                    with: .linearGradient(
                        Gradient(colors: [.clear, slate.opacity(0.06), ice.opacity(0.28)]),
                        startPoint: .zero, endPoint: CGPoint(x: width, y: 0)), lineWidth: 0.7)
                if index.isMultiple(of: 16) {
                    path.addLine(to: CGPoint(x: width, y: height))
                    path.addLine(to: CGPoint(x: 0, y: height))
                    context.fill(
                        path,
                        with: .linearGradient(
                            Gradient(colors: [.clear, slate.opacity(0.17), ice.opacity(0.13)]),
                            startPoint: CGPoint(x: width * 0.4, y: 0), endPoint: CGPoint(x: width, y: height)))
                }
            }
        }
        .background(
            RadialGradient(
                colors: [.blue.opacity(0.17), .indigo.opacity(0.04), .clear],
                center: .leading, startRadius: 0, endRadius: 265)
        )
        .accessibilityHidden(true)
    }

    private func row(_ name: String, _ detail: String, @ViewBuilder action: () -> some View) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(name).fontWeight(.medium)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            action()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func actionButton(_ title: String, tinted: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).lineLimit(1).padding(.horizontal, 12)
        }
        .buttonStyle(.luminare(tinted: tinted))
        .luminareMinHeight(24)
        .luminareRoundingBehavior(top: true, bottom: true)
        .fixedSize()
        .padding(2)
        .settingsCapsule()
    }

    private func credit(_ name: String, _ detail: String, file: String? = nil) -> some View {
        row(name, detail) {
            if let url = Bundle.main.url(forResource: file ?? name, withExtension: "txt", subdirectory: "Licenses") {
                actionButton("View License") {
                    if !NSWorkspace.shared.open(url) { failure = url.path }
                }
                .accessibilityLabel("View \(name) license")
            }
        }
    }

    private func showScripts() {
        Task { await revealScripts() }
    }

    private func revealScripts() async {
        let directory = ScriptLibrary.shared.directory
        do {
            try await ScriptLibrary.shared.prepareDirectory()
            if !NSWorkspace.shared.open(directory) { failure = directory.path }
        } catch {
            failure = error.localizedDescription
        }
    }
}
