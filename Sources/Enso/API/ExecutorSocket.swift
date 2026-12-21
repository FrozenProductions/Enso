import Darwin
import Foundation
import zlib

enum ExecutorSocket {
    static let ports: ClosedRange<UInt16> = 8390...8420

    enum Failure: LocalizedError {
        case emptyScript, invalidPort, compression, detached, busy

        var errorDescription: String? {
            switch self {
            case .emptyScript: "The saved script is empty. Save your code in the editor and try again."
            case .invalidPort: "Unsupported Executor port."
            case .compression: "Couldn’t compress the script."
            case .detached: "No local Executor found. Start Executor and try again."
            case .busy: "An Executor request is already in progress."
            }
        }
    }

    static func payload(_ script: String) throws -> Data {
        let input = Array(("OpiumwareScript " + script).utf8)
        var length = compressBound(UInt(input.count))
        var bytes = [UInt8](repeating: 0, count: Int(length))
        guard compress(&bytes, &length, input, UInt(input.count)) == Z_OK else { throw Failure.compression }
        return Data(bytes.prefix(Int(length)))
    }

    /// Opens a fresh loopback connection. Pass `nil` to probe without writing
    /// or a script to send one compressed payload before closing.
    static func request(port: UInt16, script: String?) async throws {
        guard ports.contains(port) else { throw Failure.invalidPort }
        try await Task.detached {
            let data = try script.map(payload)
            let fd = socket(AF_INET, SOCK_STREAM, 0)
            guard fd >= 0 else { throw socketError() }
            defer { close(fd) }
            var enabled: Int32 = 1
            guard setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout.size(ofValue: enabled))) == 0,
                  fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else { throw socketError() }

            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET)
            address.sin_port = port.bigEndian
            address.sin_addr = in_addr(s_addr: INADDR_LOOPBACK.bigEndian)
            let result = withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            if result != 0 {
                guard errno == EINPROGRESS else { throw socketError() }
                try waitForWrite(fd)
            }
            guard let data else { return }
            try data.withUnsafeBytes { buffer in
                guard let start = buffer.baseAddress else { return }
                var offset = 0
                while offset < buffer.count {
                    let count = send(fd, start.advanced(by: offset), buffer.count - offset, 0)
                    if count > 0 {
                        offset += count
                    } else if count < 0 && errno == EAGAIN {
                        try waitForWrite(fd)
                    } else if count == 0 || errno != EINTR {
                        throw socketError(count == 0 ? EPIPE : errno)
                    }
                }
            }
            shutdown(fd, SHUT_RDWR)
        }.value
    }

    private static func waitForWrite(_ fd: Int32) throws {
        var descriptor = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        let ready = poll(&descriptor, 1, 1000)
        guard ready > 0 else { throw socketError(ready == 0 ? ETIMEDOUT : errno) }
        var code: Int32 = 0
        var length = socklen_t(MemoryLayout.size(ofValue: code))
        guard getsockopt(fd, SOL_SOCKET, SO_ERROR, &code, &length) == 0 else { throw socketError() }
        guard code == 0 else { throw socketError(code) }
    }

    private static func socketError(_ code: Int32 = errno) -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
    }
}
