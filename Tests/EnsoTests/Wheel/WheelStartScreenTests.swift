import Foundation
import Testing

@testable import Enso

@Test @MainActor func wheelStartScreenDefaultsToHomeAndPersists() throws {
    let name = "Enso.WheelStartScreenTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let preferences = Preferences(wheelStartDefaults: defaults)
    #expect(preferences.wheelStartScreen == .home)
    preferences.wheelStartScreen = .scriptList
    #expect(Preferences(wheelStartDefaults: defaults).wheelStartScreen == .scriptList)
}

@Test func openingHomeDoesNotReadScripts() {
    let navigation = WheelNavigation(startingAt: .home) {
        Issue.record("Home should not load scripts")
        return []
    }
    #expect(navigation.screen == .main)
}

@Test func openingScriptListKeepsEmptyCreateFlowAndBackRoute() {
    let empty = WheelNavigation(startingAt: .scriptList) { [] }
    #expect(empty.controls == [.createScript, .back])

    let file = ScriptFile(url: URL(fileURLWithPath: "/virtual/Example.luau"), modified: .distantPast)
    let navigation = WheelNavigation(startingAt: .scriptList) { [file] }
    #expect(navigation.controls == [.file(file), .back])
    navigation.select(.back) { _ in }
    #expect(navigation.screen == .scripts)
    navigation.select(.back) { _ in }
    #expect(navigation.screen == .main)
}

@Test func openingScriptListFallsBackToHomeWhenUnreadable() {
    let navigation = WheelNavigation(startingAt: .scriptList) { throw CocoaError(.fileReadNoPermission) }
    #expect(navigation.screen == .main)
    #expect(navigation.controls.contains(.settings))
}
