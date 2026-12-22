import AppKit

/// Routes editor commands at the window level so Find and Go to Line shortcuts
/// still work when a panel’s text field has focus.
final class ScriptWindow: EnsoWindow {
    var nameButton = CGRect.zero
    var hostsWelcome = false
    var sendScript: ((String) async throws -> Void)?
    weak var workspace: ScriptWorkspace?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        route(event, linesOnly: true) || super.performKeyEquivalent(with: event)
    }

    override func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard let command = EditorCommand.menu(item.action) else { return super.validateMenuItem(item) }
        if command == .lineNumbers { item.state = workspace?.preferences.options.showLineNumbers == true ? .on : .off }
        if command == .wrapping { item.state = workspace?.preferences.options.wrapLongLines == true ? .on : .off }
        return canPerform(command)
    }

    private func canPerform(_ command: EditorCommand) -> Bool {
        guard let workspace, attachedSheet == nil else { return false }
        if command == .lineNumbers || command == .wrapping { return true }
        guard workspace.naming == nil else { return false }
        switch command {
        case .execute: return !hostsWelcome && sendScript != nil && workspace.canExecute
        case .save: return !workspace.isBusy && workspace.canSave
        case .saveCopy: return !workspace.isBusy
        case .next, .previous, .previousFromField: return workspace.search.canNavigate
        case .closePanel: return workspace.search.isVisible || workspace.goToLine.isVisible
        default: return true
        }
    }

    @objc func executeScript(_ sender: Any?) { dispatch(.execute) }
    @objc func saveScript(_ sender: Any?) { dispatch(.save) }
    @objc func saveCopy(_ sender: Any?) { dispatch(.saveCopy) }
    @objc func toggleLineNumbers(_ sender: Any?) { dispatch(.lineNumbers) }
    @objc func toggleWrapping(_ sender: Any?) { dispatch(.wrapping) }
    @objc func toggleFind(_ sender: Any?) { dispatch(.find) }
    @objc func toggleReplace(_ sender: Any?) { dispatch(.replace) }
    @objc func toggleGoToLine(_ sender: Any?) { dispatch(.goToLine) }
    @objc func findNext(_ sender: Any?) { dispatch(.next) }
    @objc func findPrevious(_ sender: Any?) { dispatch(.previous) }

    private func dispatch(_ command: EditorCommand) {
        guard canPerform(command), let workspace else { return }
        let search = workspace.search
        let goToLine = workspace.goToLine
        switch command {
        case .execute:
            guard let sendScript else { return }
            Task {
                await workspace.execute(confirm: { name, needsName in
                    await workspace.prompts.execution(self, name, needsName)
                }, send: sendScript)
            }
        case .save: workspace.requestSave()
        case .saveCopy: workspace.beginNaming(.copy)
        case .lineNumbers: workspace.preferences.options.showLineNumbers.toggle()
        case .wrapping: workspace.preferences.options.wrapLongLines.toggle()
        case .find:
            goToLine.close()
            if search.isVisible { search.close() } else { search.show() }
        case .replace:
            goToLine.close()
            search.toggleReplace()
        case .goToLine:
            search.close()
            if goToLine.isVisible { goToLine.close() } else { goToLine.show() }
        case .closePanel:
            if goToLine.isVisible { goToLine.close() } else { search.close() }
        case .next: search.move()
        case .previous, .previousFromField: search.move(backward: true)
        default: break // Line edits are handled only by the focused text view.
        }
    }

    private func route(_ event: NSEvent, linesOnly: Bool = false) -> Bool {
        guard let command = EditorCommand.classify(
            code: event.keyCode, key: event.charactersIgnoringModifiers, flags: event.modifierFlags)
        else { return false }
        // Option-arrows can bypass performKeyEquivalent and go straight to sendEvent.
        if let editor = firstResponder as? LuauTextView, editor.handleLineCommand(command) { return true }
        guard !linesOnly, let workspace, workspace.naming == nil else { return false }
        switch command {
        case .execute:
            guard !hostsWelcome else { return false }
            if event.isARepeat { return true }
        case .previousFromField:
            guard workspace.search.isVisible, let field = firstResponder as? NSTextView,
                  field.isFieldEditor, !field.hasMarkedText() else { return false }
        case .next, .previous:
            guard workspace.search.isVisible else { return false }
        case .closePanel:
            guard canPerform(command) else { return false }
        case .find, .replace, .goToLine: break
        default: return false
        }
        dispatch(command)
        return true
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, route(event) { return }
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
