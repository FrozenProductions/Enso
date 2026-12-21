import AppKit

/// Routes editor commands at the window level so Find and Go to Line shortcuts
/// still work when a panel’s text field has focus.
final class ScriptWindow: EnsoWindow {
    var nameButton = CGRect.zero
    var hostsWelcome = false
    weak var workspace: ScriptWorkspace?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let editor = firstResponder as? LuauTextView, editor.handleLineCommand(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(executeScript(_:)):
            return canExecute
        case #selector(saveScript(_:)):
            return workspace?.canSave == true && workspace?.naming == nil
        case #selector(findNext(_:)), #selector(findPrevious(_:)):
            return workspace?.search.canNavigate == true && workspace?.naming == nil
        case #selector(saveCopy(_:)), #selector(toggleFind(_:)), #selector(toggleReplace(_:)), #selector(toggleGoToLine(_:)):
            return workspace != nil && workspace?.naming == nil
        case #selector(toggleLineNumbers(_:)):
            item.state = EditorPreferences.shared.options.showLineNumbers ? .on : .off
            return true
        case #selector(toggleWrapping(_:)):
            item.state = EditorPreferences.shared.options.wrapLongLines ? .on : .off
            return true
        default:
            return super.validateMenuItem(item)
        }
    }

    private var canExecute: Bool {
        !hostsWelcome && attachedSheet == nil && workspace?.canExecute == true
    }

    @objc func executeScript(_ sender: Any?) {
        guard canExecute, let workspace else { return }
        Task {
            await workspace.execute(confirm: { name, needsName in
                await ExecutionPrompt.present(in: self, name: name, needsName: needsName)
            }, send: Executor.shared.execute)
        }
    }

    @objc func saveScript(_ sender: Any?) { workspace?.requestSave() }
    @objc func saveCopy(_ sender: Any?) { workspace?.beginNaming(.copy) }
    @objc func toggleLineNumbers(_ sender: Any?) { EditorPreferences.shared.options.showLineNumbers.toggle() }
    @objc func toggleWrapping(_ sender: Any?) { EditorPreferences.shared.options.wrapLongLines.toggle() }

    @objc func toggleFind(_ sender: Any?) {
        guard let workspace else { return }
        workspace.goToLine.close()
        if workspace.search.isVisible { workspace.search.close() } else { workspace.search.show() }
    }

    @objc func toggleReplace(_ sender: Any?) {
        workspace?.goToLine.close()
        workspace?.search.toggleReplace()
    }

    @objc func toggleGoToLine(_ sender: Any?) {
        guard let workspace else { return }
        workspace.search.close()
        if workspace.goToLine.isVisible { workspace.goToLine.close() } else { workspace.goToLine.show() }
    }

    @objc func findNext(_ sender: Any?) { workspace?.search.move() }
    @objc func findPrevious(_ sender: Any?) { workspace?.search.move(backward: true) }

    private func handlePanelShortcut(_ event: NSEvent) -> Bool {
        guard let workspace, workspace.naming == nil else { return false }
        let search = workspace.search
        let modifiers = event.modifierFlags.intersection([.command, .shift, .control, .option])
        let key = event.charactersIgnoringModifiers?.lowercased()
        let goToLine = workspace.goToLine
        if modifiers == .command, event.keyCode == 36 || event.keyCode == 76 {
            guard !hostsWelcome else { return false }
            if !event.isARepeat { executeScript(nil) }
        } else if modifiers == .command, key == "p" {
            toggleGoToLine(nil)
        } else if goToLine.isVisible, modifiers.isEmpty, event.keyCode == 53 {
            goToLine.close()
        } else if modifiers == [.command, .option], key == "f" {
            toggleReplace(nil)
        } else if modifiers == .command, key == "f" {
            toggleFind(nil)
        } else if search.isVisible, modifiers.isEmpty, event.keyCode == 53 {
            search.close()
        } else if search.isVisible, modifiers == .shift, event.keyCode == 36,
            let field = firstResponder as? NSTextView, field.isFieldEditor, !field.hasMarkedText()
        {
            search.move(backward: true)
        } else if search.isVisible, key == "g", modifiers == .command || modifiers == [.command, .shift] {
            search.move(backward: modifiers.contains(.shift))
        } else {
            return false
        }
        return true
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            if handlePanelShortcut(event) { return }
            // Option-arrow events can bypass key equivalents and go straight to the responder.
            if let editor = firstResponder as? LuauTextView, editor.handleLineCommand(event) { return }
        }
        if event.type == .leftMouseDown, isHeaderBackground(event.locationInWindow) {
            performDrag(with: event)
            return
        }
        super.sendEvent(event)
    }

    private func isHeaderBackground(_ location: CGPoint) -> Bool {
        if hostsWelcome { return isHeaderDragLocation(location) }
        guard let contentView else { return false }
        let point = CGPoint(
            x: location.x - EditorCard.inset, y: contentView.bounds.height - location.y - EditorCard.inset)
        guard point.y >= 0, point.y < EditorCard.headerHeight,
            !nameButton.contains(point)
        else { return false }
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            if let button = standardWindowButton(kind), button.bounds.contains(button.convert(location, from: nil)) {
                return false
            }
        }
        return true
    }
}
