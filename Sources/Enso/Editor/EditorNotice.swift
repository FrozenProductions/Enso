import Foundation

struct EditorNotice {
    enum Result: Equatable {
        case saved, sent, failure(String)
    }

    let result: Result
    let deadline: ContinuousClock.Instant

    init(_ result: Result) {
        self.result = result
        if case .failure = result { deadline = .now + .seconds(4) }
        else { deadline = .now + .milliseconds(1500) }
    }

    var message: String {
        switch result {
        case .saved: "Saved"
        case .sent: "Sent to executor"
        case .failure(let message): message
        }
    }

    var isFailure: Bool {
        if case .failure = result { return true }
        return false
    }
}
