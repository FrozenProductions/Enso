import Foundation

/// Captures the order and page at drag start so cancellation can undo a
/// preview even after the pointer has crossed several pages.
struct ScriptReorder {
    let file: ScriptFile
    var original: [ScriptFile]
    let startPage: Int
    var pointer: CGPoint
    var target: WheelOption?
    var arrow: WheelOption? {
        target == .next || target == .previous ? target : nil
    }
    var canDrop: Bool {
        if case .file = target { return true }
        return didTurn
    }
    var didTurn = false
}

extension WheelNavigation {
    func dragScript(_ file: ScriptFile, to target: WheelOption?, at pointer: CGPoint) {
        guard case .library(let page) = screen else { return }
        if reorder == nil {
            guard page.files.contains(file) else { return }
            reorder = ScriptReorder(file: file, original: files, startPage: page.index, pointer: pointer)
        }
        reorder?.pointer = pointer
        // Previous becomes Back on the first page while the pointer is still on it.
        if target == .back, reorder?.arrow == .previous, reorder?.didTurn == true { return }
        if reorder?.target != target {
            reorder?.target = target
            reorder?.didTurn = false
        }
        guard case .file(let destination) = target, destination != file,
              let index = files.firstIndex(of: destination) else { return }
        moveDraggedScript(to: index)
    }

    /// Moves the dragged file across the page boundary while hovering over an
    /// enabled arrow. After a turn the user can release without moving the pointer.
    @discardableResult
    func turnDragPage() -> Bool {
        guard let arrow = reorder?.arrow, case .library(let page) = screen,
              controls.contains(arrow) else { return false }
        let boundary = page.index * ScriptPage.capacity
        moveDraggedScript(to: arrow == .next ? boundary + ScriptPage.capacity : boundary - 1)
        reorder?.didTurn = true
        return true
    }

    private func moveDraggedScript(to index: Int) {
        guard let file = reorder?.file, let source = files.firstIndex(of: file) else { return }
        var preview = files
        preview.remove(at: source)
        preview.insert(file, at: index)
        showScripts(preview, page: index / ScriptPage.capacity, selected: file)
    }

    /// Enqueue before suspending so a rename or refresh cannot overtake the drop.
    @MainActor
    func persistOrder(_ order: [ScriptFile], in library: ScriptLibrary) {
        let save = library.saveOrder(order)
        Task { [weak self] in
            do {
                try await save.value
            } catch {
                NSLog("Couldn’t persist script order: %@", error.localizedDescription)
                guard let self else { return }
                // A second drag may already be previewing another order. Only
                // change what cancellation restores, leaving its preview intact.
                if reorder?.original == order {
                    reorder?.original = library.files
                    return
                }
                guard reorder == nil, files == order else { return }
                applyLibrarySnapshot(library.files)
            }
        }
    }

    /// Restores the starting page and order on cancellation. A committed drag
    /// calls `save` once, and only if the final order changed.
    func finishReorder(commit: Bool, save: ([ScriptFile]) -> Void) {
        guard let reorder else { return }
        self.reorder = nil
        if !commit {
            showScripts(reorder.original, page: reorder.startPage, selected: reorder.file)
        } else if files != reorder.original {
            save(files)
        }
    }
}
