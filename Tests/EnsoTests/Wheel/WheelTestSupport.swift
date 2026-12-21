import Foundation

@testable import Enso

func wheelTestScripts(_ count: Int) -> [ScriptFile] {
    (0..<count).map {
        ScriptFile(url: URL(fileURLWithPath: "/virtual/\($0).luau"), modified: .distantPast, fileNumber: UInt64($0))
    }
}
