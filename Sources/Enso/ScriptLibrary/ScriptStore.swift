import Foundation

/// A library entry as it appeared when listed. The URL identifies the row, while
/// `fileNumber` helps detect a different file that later takes the same path.
struct ScriptFile: Identifiable, Hashable {
    let url: URL
    let modified: Date
    var fileNumber: UInt64? = nil
    var id: URL { url }
    var name: String { url.deletingPathExtension().lastPathComponent }
}

/// Manages scripts in one directory. The files live on disk and the wheel order
/// is stored separately in defaults under the directory’s path.
struct ScriptStore: Sendable {
    var moveToTrash: @Sendable (URL) throws -> Void = { url in
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }
    let directory: URL
    // UserDefaults supports concurrent access. Keep the unchecked boundary local to it.
    private struct OrderDefaults: @unchecked Sendable { let value: UserDefaults }
    private let defaults: OrderDefaults
    private var orderDefaults: UserDefaults { defaults.value }

    init(directory: URL = URL.applicationSupportDirectory.appending(path: "Enso/Scripts", directoryHint: .isDirectory),
         orderDefaults: UserDefaults = .standard) {
        self.directory = directory
        defaults = OrderDefaults(value: orderDefaults)
    }

    enum Failure: LocalizedError {
        case invalidName, duplicate, changed, unavailable, caseOnly, orderNotSaved

        var errorDescription: String? {
            switch self {
            case .orderNotSaved: "Couldn’t save the script order."
            case .invalidName: "Enter a name without slashes, colons, or a leading dot."
            case .duplicate: "A script with this name already exists. Choose another name."
            case .unavailable: "This script is no longer available. Check the refreshed list and try again."
            case .caseOnly: "This volume could not change only the capitalization. Choose a different name first."
            case .changed: "The file changed on disk. Save a copy under another name to keep your edits."
            }
        }
    }

    func prepareDirectory() throws {
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        let folder = try manager.attributesOfItem(atPath: directory.path)
        guard folder[.type] as? FileAttributeType == .typeDirectory else { throw Failure.unavailable }
    }

    func directoryDate() throws -> Date? {
        try FileManager.default.attributesOfItem(atPath: directory.path)[.modificationDate] as? Date
    }

    private var orderKey: String { "scriptOrder." + directory.standardizedFileURL.path }

    func saveOrder(_ files: [ScriptFile]) throws {
        let names = files.map { $0.url.lastPathComponent }
        writeOrder(names)
        // Defaults exposes the effective preference immediately, but disk writes are asynchronous.
        guard (orderDefaults.stringArray(forKey: orderKey) ?? []) == names else { throw Failure.orderNotSaved }
    }

    private func writeOrder(_ names: [String]) {
        if names.isEmpty {
            orderDefaults.removeObject(forKey: orderKey)
        } else {
            orderDefaults.set(names, forKey: orderKey)
        }
    }

    private func replaceInOrder(_ url: URL, with target: URL?) {
        guard var names = orderDefaults.stringArray(forKey: orderKey),
              let index = names.firstIndex(of: url.lastPathComponent) else { return }
        names.remove(at: index)
        if let target { names.insert(target.lastPathComponent, at: index) }
        writeOrder(names)
    }

    /// Lists visible, regular `.luau` files in saved order. Files without a saved
    /// position follow, newest first, with names breaking ties.
    func list() throws -> [ScriptFile] {
        try prepareDirectory()
        let manager = FileManager.default
        let urls = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        let files = try urls.compactMap { url -> ScriptFile? in
            guard url.pathExtension == ScriptName.fileExtension else { return nil }
            let attributes = try manager.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else { return nil }
            return ScriptFile(url: url, modified: attributes[.modificationDate] as? Date ?? .distantPast,
                              fileNumber: (attributes[.systemFileNumber] as? NSNumber)?.uint64Value)
        }
        return ordered(files)
    }

    func ordered(_ files: [ScriptFile]) -> [ScriptFile] {
        let names = orderDefaults.stringArray(forKey: orderKey) ?? []
        let ranks = Dictionary(names.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
        return files.sorted {
            let left = ranks[$0.url.lastPathComponent] ?? Int.max
            let right = ranks[$1.url.lastPathComponent] ?? Int.max
            if left != right { return left < right }
            if $0.modified == $1.modified { return $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            return $0.modified > $1.modified
        }
    }

    private func occupiedFilenames(excluding current: URL? = nil) throws -> ScriptName.Occupied {
        try prepareDirectory()
        // Directories, symlinks, and differently-cased extensions also reserve names.
        let entries = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        return ScriptName.Occupied(entries, excluding: current?.lastPathComponent)
    }

    func availableName() throws -> String {
        try occupiedFilenames().availableName()
    }

    func read(_ url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
    }

    func create(_ text: String, named name: String) throws -> URL {
        let url = try destination(name)
        try Data(text.utf8).write(to: url, options: .withoutOverwriting)
        return url
    }

    /// Checks the file against the exact UTF-8 bytes last loaded or saved before writing.
    /// Throws `Failure.changed` on a mismatch, even for equivalent Unicode spellings.
    func update(_ text: String, at url: URL, original: String) throws {
        try checkContents(at: url, original: original)
        try Data(text.utf8).write(to: url, options: .atomic)
    }

    private func checkContents(at url: URL, original: String) throws {
        guard try Data(contentsOf: url) == Data(original.utf8) else { throw Failure.changed }
    }

    /// Rechecks the directory entry without following symbolic links. Throws
    /// `Failure.unavailable` if the path no longer matches a library entry or
    /// the recorded file number has changed.
    func member(_ file: ScriptFile) throws -> ScriptFile {
        let url = file.url.standardizedFileURL
        guard url.isFileURL, url.pathExtension == ScriptName.fileExtension, !url.lastPathComponent.hasPrefix("."),
              url.deletingLastPathComponent().path.utf8.elementsEqual(directory.standardizedFileURL.path.utf8)
        else { throw Failure.unavailable }
        try prepareDirectory()
        let manager = FileManager.default
        guard let attributes = try? manager.attributesOfItem(atPath: url.path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              let values = try? URL(fileURLWithPath: url.path).resourceValues(forKeys: [.isHiddenKey, .nameKey]),
              values.isHidden != true, values.name?.utf8.elementsEqual(url.lastPathComponent.utf8) == true
        else { throw Failure.unavailable }
        let number = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value
        guard file.fileNumber == nil || file.fileNumber == number else { throw Failure.unavailable }
        return ScriptFile(url: url, modified: attributes[.modificationDate] as? Date ?? .distantPast, fileNumber: number)
    }

    func trash(_ file: ScriptFile) throws {
        let url = try member(file).url
        try moveToTrash(url)
        replaceInOrder(url, with: nil)
    }

    func rename(_ url: URL, to name: String, original: String) throws -> URL {
        try rename(ScriptFile(url: url, modified: .distantPast), to: name, original: original)
    }

    func rename(_ file: ScriptFile, to name: String, original: String) throws -> URL {
        let target = try destination(name, excluding: file.url)
        let url = try member(file).url
        if target.lastPathComponent != url.lastPathComponent {
            try checkContents(at: url, original: original)
            // The exclusive rename never overwrites a file, even one created after validation.
            guard renameatx_np(AT_FDCWD, url.path, AT_FDCWD, target.path, UInt32(RENAME_EXCL)) == 0 else {
                let code = errno
                if code == EEXIST {
                    if ScriptName.key(target.lastPathComponent) == ScriptName.key(url.lastPathComponent) {
                        throw Failure.caseOnly
                    }
                    throw Failure.duplicate
                }
                throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
            }
            replaceInOrder(url, with: target)
        }
        return target
    }

    /// Validates a proposed name and returns its `.luau` URL without reserving it.
    /// Pass the current URL for a rename so a change in capitalization is allowed.
    func destination(_ proposed: String, excluding current: URL? = nil) throws -> URL {
        let name = try ScriptName(proposed)
        let names = try occupiedFilenames(excluding: current)
        guard !names.contains(name) else { throw Failure.duplicate }
        return directory.appending(component: name.filename)
    }
}
