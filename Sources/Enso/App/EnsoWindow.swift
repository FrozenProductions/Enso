import AppKit
import Luminare

// Track the editor, Settings and welcome window. The wheel and morph overlays are panels.
@MainActor
class EnsoWindow: LuminareStyledWindow {
    private static let openWindows = NSHashTable<EnsoWindow>.weakObjects()

    static var hasOpenWindows: Bool { openWindows.anyObject != nil }

    func prepareForPresentation() {
        // Track the lifetime of a presentation across hiding, minimizing and Space changes.
        Self.openWindows.add(self)
        Self.applyActivationPolicy(.regular)
        if NSApp.isHidden { NSApp.unhide(nil) }
        if isMiniaturized { deminiaturize(nil) }
    }

    override func close() {
        super.close()
        guard Self.openWindows.contains(self) else { return }
        Self.openWindows.remove(self)
        if !Self.hasOpenWindows { Self.applyActivationPolicy(.accessory) }
    }

    private static func applyActivationPolicy(_ policy: NSApplication.ActivationPolicy) {
        guard NSApp.activationPolicy() != policy else { return }
        if !NSApp.setActivationPolicy(policy) {
            NSLog("Could not change Enso activation policy to %ld", policy.rawValue)
        }
    }
}
