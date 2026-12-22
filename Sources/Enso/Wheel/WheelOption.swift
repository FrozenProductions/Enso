import SwiftUI

/// A zero-based page of the library. Clamping keeps the page valid after
/// deletions, with a single Create Script page for an empty library.
struct ScriptPage: Hashable {
    static let capacity = 6
    private static let navigationWidth = 360.0 / Double(capacity + 2)

    static func leftNavigation(_ option: WheelOption = .back) -> WheelSlice {
        WheelSlice(option, center: 270, width: navigationWidth)
    }

    let files: [ScriptFile]
    let index: Int
    let count: Int

    init(_ scripts: [ScriptFile], page: Int = 0) {
        count = max(1, (scripts.count + Self.capacity - 1) / Self.capacity)
        index = min(max(0, page), count - 1)
        files = Array(scripts.dropFirst(index * Self.capacity).prefix(Self.capacity))
    }

    var sectors: [WheelSlice] {
        let left: WheelOption = index == 0 ? .back : .previous
        let navigationWidth = Self.navigationWidth
        let rightArrow = WheelSlice(.next, center: 90, width: navigationWidth)
        let leftArrow = Self.leftNavigation(left)
        if files.count < 2 {
            let action = files.first.map(WheelOption.file) ?? .createScript
            return [
                WheelSlice(action, center: 0, width: 180 - navigationWidth),
                rightArrow, leftArrow,
            ]
        }

        // Divide each arc independently so an odd number of files leaves no gaps.
        let split = (files.count + 1) / 2
        func arc(_ group: ArraySlice<ScriptFile>, around midpoint: Double) -> [WheelSlice] {
            let width = (180 - navigationWidth) / Double(group.count)
            return group.enumerated().map { index, file in
                let offset = Double(index) - Double(group.count - 1) / 2
                return WheelSlice(.file(file), center: midpoint + offset * width, width: width)
            }
        }
        return arc(files.prefix(split), around: 0)
            + [rightArrow]
            + arc(files.dropFirst(split), around: 180)
            + [leftArrow]
    }
}

/// A sector measured clockwise in degrees from twelve o’clock. It includes
/// its starting edge and excludes its ending edge so adjacent hits are unambiguous.
struct WheelSlice {
    let option: WheelOption
    let center: Double
    let width: Double
    init(_ option: WheelOption, center: Double, width: Double) {
        self.option = option
        self.center = center
        self.width = width
    }

    func contains(_ angle: Double) -> Bool {
        let delta = (angle - center).remainder(dividingBy: 360)
        return delta >= -width / 2 && delta < width / 2
    }
}

enum WheelStartScreen: String {
    case home, scriptList
}

/// Defines the sectors used for drawing and hit testing. Their order also
/// determines Tab order after disabled options are filtered out.
enum WheelScreen: Hashable {
    case main, scripts
    case library(ScriptPage)
    case scriptActions(ScriptFile, page: Int)

    var sectors: [WheelSlice] {
        let items: [WheelOption]
        switch self {
        case .main: items = [.scripts, .roblox, .quit, .settings]
        case .scripts:
            return [
                WheelSlice(.viewScripts, center: 45, width: 90),
                WheelSlice(.createScript, center: 135, width: 90),
                WheelSlice(.back, center: 270, width: 180),
            ]
        case .library(let page): return page.sectors
        case .scriptActions(let file, _):
            let back = ScriptPage.leftNavigation()
            // Use the entire right half for Execute and keep the list’s Back wedge at 9 o’clock.
            let openWidth = 360 - (back.center + back.width / 2)
            let deleteWidth = back.center - back.width / 2 - 180
            return [
                WheelSlice(.scriptAction(.execute, file), center: 90, width: 180),
                WheelSlice(.scriptAction(.open, file), center: 360 - openWidth / 2, width: openWidth),
                WheelSlice(.scriptAction(.trash, file), center: 180 + deleteWidth / 2, width: deleteWidth),
                back,
            ]
        }
        let width = 360 / Double(items.count)
        return items.enumerated().map { WheelSlice($1, center: Double($0) * width, width: width) }
    }

    func isEnabled(_ option: WheelOption) -> Bool {
        if case .library(let page) = self, option == .next { return page.index + 1 < page.count }
        return true
    }
}

/// Holds the current screen, keyboard focus and full library order for one
/// wheel presentation. During a drag, `files` reflects the preview order.
@Observable
final class WheelNavigation {
    private(set) var layout = WheelLayout(.main)
    private(set) var screen: WheelScreen {
        get { layout.screen }
        set { layout = WheelLayout(newValue) }
    }
    private(set) var files: [ScriptFile] = []
    var reorder: ScriptReorder?
    var isPresented = false
    var focus: WheelOption?
    var showsFocus = false
    var visibleFocus: WheelOption? { showsFocus ? focus : nil }

    func fallbackToHome() {
        screen = .main
        focus = nil
    }

    var controls: [WheelOption] { layout.controls }

    func stepFocus(backward: Bool) {
        let items = controls
        guard !items.isEmpty else { return }
        showsFocus = true
        let current = focus.flatMap(items.firstIndex) ?? (backward ? 0 : -1)
        focus = items[(current + (backward ? -1 : 1) + items.count) % items.count]
    }

    func applyLibrarySnapshot(_ updated: [ScriptFile]) {
        switch screen {
        case .library(let page):
            let focus = self.focus
            showScripts(updated, page: page.index)
            if let focus, controls.contains(focus) { self.focus = focus }
        case .scriptActions(let file, _):
            refresh(updated, replacing: file, with: file.url)
        default: break
        }
    }

    /// Keeps the action screen open if the target still identifies the selected file.
    /// Otherwise returns to the list and focuses the nearest remaining entry.
    func refresh(_ updated: [ScriptFile], replacing file: ScriptFile, with target: URL?) {
        guard case .scriptActions(_, let page) = screen else { return }
        let oldIndex = files.firstIndex(of: file) ?? page * ScriptPage.capacity
        if let target, let index = updated.firstIndex(where: { item in
            item.url.standardizedFileURL == target.standardizedFileURL
                && (file.fileNumber == nil || file.fileNumber == item.fileNumber)
        }) {
            files = updated
            let current = updated[index]
            screen = .scriptActions(current, page: index / ScriptPage.capacity)
            if case .scriptAction(let action, _) = focus { focus = .scriptAction(action, current) }
        } else {
            let index = min(oldIndex, max(0, updated.count - 1))
            showScripts(updated, page: index / ScriptPage.capacity)
            focus = updated.isEmpty ? .createScript : .file(updated[index])
        }
    }

    func showScripts(_ scripts: [ScriptFile], page: Int = 0, selected: ScriptFile? = nil) {
        files = scripts
        let library = ScriptPage(files, page: page)
        screen = .library(library)
        focus = selected.flatMap { file in
            library.files.first { $0.url.standardizedFileURL == file.url.standardizedFileURL }.map(WheelOption.file)
        }
    }

    /// Handles navigation locally and calls `perform` for actions that need the host.
    /// Ignores options that are disabled or no longer on the current screen.
    func select(_ option: WheelOption, showingFocus: Bool = false, perform: (WheelOption) -> Void) {
        guard controls.contains(option) else { return }
        showsFocus = showingFocus
        switch option {
        case .scripts:
            focus = nil
            screen = .scripts
        case .back:
            if case .scriptActions(let file, let page) = screen {
                showScripts(files, page: page, selected: file)
            } else {
                focus = nil
                screen = screen == .scripts ? .main : .scripts
            }
        case .next, .previous:
            guard case .library(let page) = screen else { return }
            showScripts(files, page: page.index + (option == .next ? 1 : -1))
        case .file(let file):
            guard case .library(let page) = screen else { return }
            focus = nil
            screen = .scriptActions(file, page: page.index)
        case .viewScripts, .scriptAction, .createScript, .settings, .roblox, .quit:
            focus = option
            perform(option)
        }
    }
}

enum WheelOption: Hashable {
    case scripts, roblox, quit, settings, back, createScript, viewScripts
    case file(ScriptFile), scriptAction(ScriptAction, ScriptFile)
    case next, previous

    var title: String {
        switch self {
        case .scripts: "Scripts"
        case .roblox: "Open Roblox"
        case .quit: "Quit"
        case .settings: "Settings"
        case .back: "Back"
        case .createScript: "Create Script"
        case .viewScripts: "View Scripts"
        case .file(let file): file.name
        case .scriptAction(let action, _): action.title
        case .next: "Next Page"
        case .previous: "Previous Page"
        }
    }

    var displayTitle: String {
        let full = title
        guard case .file = self, full.count > 22 else { return full }
        return String(full.prefix(11)) + "…" + String(full.suffix(10))
    }

    @ViewBuilder
    var icon: some View {
        switch self {
        case .file(let file):
            VStack(spacing: 4) {
                Image(systemName: "doc.text").font(.system(size: 23))
                Text(displayTitle)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 92)
            }
            .help(file.url.lastPathComponent)
        case .scriptAction(let action, _):
            VStack(spacing: 4) {
                Image(systemName: action.symbol).font(.system(size: 23))
                Text(action.title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
            }
        case .next:
            Image(systemName: "chevron.right")
        case .previous:
            Image(systemName: "chevron.left")
        case .back:
            Image(systemName: "arrow.left")
        case .viewScripts:
            Image(systemName: "list.bullet.rectangle")
        case .createScript:
            Image(systemName: "doc.badge.plus")
        case .scripts:
            Image(systemName: "chevron.left.forwardslash.chevron.right")
        case .roblox:
            Rectangle().strokeBorder(lineWidth: 12)
                .frame(width: 34, height: 34)
                .rotationEffect(.degrees(14))
        case .quit:
            Image(systemName: "power")
        case .settings:
            Image(systemName: "gearshape")
        }
    }
}

struct WheelHighlight {
    let rotation: Double
    let transitionID: Int

    init(previous: WheelHighlight?, angle: Double) {
        let start = previous?.rotation ?? angle
        let delta = (angle - start).remainder(dividingBy: 360)
        rotation = start + delta
        // Give opposite sectors separate transitions so neither sweeps over a third item.
        transitionID = (previous?.transitionID ?? 0) + (abs(delta) == 180 ? 1 : 0)
    }
}
