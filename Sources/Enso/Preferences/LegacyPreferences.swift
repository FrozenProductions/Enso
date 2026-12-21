import Foundation

@MainActor
enum LegacyPreferences {
    static let bundleID = "local.newui.Orbit"
    private static let migrated = "didMigrateOrbitPreferences"

    /// Imports missing preferences and script ordering from Orbit once. Run before
    /// the shared stores read defaults so they see the imported values.
    static func migrate(in defaults: UserDefaults = .standard, from domain: String = bundleID) {
        guard !defaults.bool(forKey: migrated) else { return }
        // Import user choices only. Old builds also recorded onboarding during development.
        let keys: Set<String> = [
            ShortcutStore.storageKey, "appAccent", "appTheme", "startHidden", "returnAfterSettings",
            "wheelStartScreen", "wheelPosition", "wheelSize", "glassDimming", "selectionOpacity",
            "showLabels", "zoomIcons", "wheelHapticFeedback", "animationDuration", "editorOptions",
            "SUEnableAutomaticChecks", "SUAutomaticallyUpdate",
        ]
        for (key, value) in defaults.persistentDomain(forName: domain) ?? [:] {
            guard keys.contains(key) || key.hasPrefix("scriptOrder."), defaults.object(forKey: key) == nil else {
                continue
            }
            defaults.set(value, forKey: key)
        }
        defaults.set(true, forKey: migrated)
    }
}
