import AppKit

@main
@MainActor
enum EnsoApp {
    // NSApplication holds its delegate weakly.
    private static let delegate = EnsoDelegate()

    static func main() {
        let app = NSApplication.shared
        LegacyPreferences.migrate()
        app.delegate = delegate
        AppMenu(delegate: delegate).install(on: app)
        app.run()
    }
}
