import AppKit

@MainActor
struct AppMenu {
    let main = NSMenu()
    private let services: NSMenu
    private let window: NSMenu
    private let help: NSMenu

    init(delegate: EnsoDelegate) {
        let enso = main.section("Enso")
        enso.command("About Enso", #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
        enso.addItem(.separator())
        enso.command("Settings…", #selector(EnsoDelegate.showSettings(_:)), ",", target: delegate)
        enso.addItem(.separator())
        services = enso.section("Services")
        enso.addItem(.separator())
        enso.command("Hide Enso", #selector(NSApplication.hide(_:)), "h")
        enso.command("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
        enso.command("Show All", #selector(NSApplication.unhideAllApplications(_:)))
        enso.addItem(.separator())
        enso.command("Quit Enso", #selector(NSApplication.terminate(_:)), "q")

        let file = main.section("File")
        file.command("New", #selector(EnsoDelegate.newScript(_:)), "n", target: delegate)
        file.command("Open…", #selector(EnsoDelegate.openScript(_:)), "o", target: delegate)
        file.addItem(.separator())
        file.command("Save", #selector(ScriptWindow.saveScript(_:)), "s")
        file.command("Save a Copy…", #selector(ScriptWindow.saveCopy(_:)), "s", [.command, .shift])
        file.addItem(.separator())
        file.command("Execute Script", #selector(ScriptWindow.executeScript(_:)), "\r")
        file.addItem(.separator())
        file.command("Close", #selector(NSWindow.performClose(_:)), "w")

        let edit = main.section("Edit")
        edit.command("Undo", Selector(("undo:")), "z")
        edit.command("Redo", Selector(("redo:")), "z", [.command, .shift])
        edit.addItem(.separator())
        edit.command("Cut", #selector(NSText.cut(_:)), "x")
        edit.command("Copy", #selector(NSText.copy(_:)), "c")
        edit.command("Paste", #selector(NSText.paste(_:)), "v")
        edit.command("Select All", #selector(NSText.selectAll(_:)), "a")
        edit.addItem(.separator())
        edit.command("Find…", #selector(ScriptWindow.toggleFind(_:)), "f")
        edit.command("Find and Replace…", #selector(ScriptWindow.toggleReplace(_:)), "f", [.command, .option])
        edit.command("Find Next", #selector(ScriptWindow.findNext(_:)), "g")
        edit.command("Find Previous", #selector(ScriptWindow.findPrevious(_:)), "g", [.command, .shift])
        edit.command("Go to Line…", #selector(ScriptWindow.toggleGoToLine(_:)), "p")

        let view = main.section("View")
        view.command("Show Line Numbers", #selector(ScriptWindow.toggleLineNumbers(_:)))
        view.command("Wrap Long Lines", #selector(ScriptWindow.toggleWrapping(_:)))
        view.addItem(.separator())
        view.command("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])

        window = main.section("Window")
        window.command("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")
        window.command("Zoom", #selector(NSWindow.performZoom(_:)))
        window.addItem(.separator())
        window.command("Bring All to Front", #selector(NSApplication.arrangeInFront(_:)))

        help = main.section("Help")
        help.command("Welcome to Enso…", #selector(EnsoDelegate.showWelcome(_:)), target: delegate)
        help.command("Enso Help", #selector(EnsoDelegate.showGuide(_:)), "?", target: delegate)
    }

    func install(on app: NSApplication) {
        app.mainMenu = main
        app.servicesMenu = services
        app.windowsMenu = window
        app.helpMenu = help
    }
}

private extension NSMenu {
    func section(_ title: String) -> NSMenu {
        let menu = NSMenu(title: title)
        addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = menu
        return menu
    }

    func command(
        _ title: String, _ action: Selector, _ key: String = "",
        _ modifiers: NSEvent.ModifierFlags = .command, target: AnyObject? = nil
    ) {
        let equivalent = modifiers.contains(.shift) ? key.uppercased() : key
        let item = addItem(withTitle: title, action: action, keyEquivalent: equivalent)
        item.keyEquivalentModifierMask = modifiers
        item.target = target
    }
}
