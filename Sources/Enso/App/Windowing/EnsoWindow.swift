import AppKit
import Luminare

/// Keeps Enso in the Dock while an editor, Settings or welcome window is open.
/// The wheel and transition panels do not participate in this count.
@MainActor
class EnsoWindow: LuminareStyledWindow {
    private static let openWindows = NSHashTable<EnsoWindow>.weakObjects()

    var preferences: Preferences?

    override var animationBehavior: NSWindow.AnimationBehavior {
        get { preferences?.disableAnimations == true ? .none : super.animationBehavior }
        set { super.animationBehavior = newValue }
    }

    static var hasOpenWindows: Bool { openWindows.anyObject != nil }

    /// Call before showing the window. It stays registered until `close()`,
    /// including while hidden or minimized.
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
