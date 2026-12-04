import Darwin
import Foundation

enum ClientError: LocalizedError {
    case daemonDown
    case server(String)
    case protocolError(String)

    var errorDescription: String? {
        switch self {
        case .daemonDown: "The Quartzo service is not running (install it with: sudo quartzo install)"
        case .server(let message): message
        case .protocolError(let message): "Daemon response: \(message)"
        }
    }
}

enum Client {
    static var socketPath: String {
        ProcessInfo.processInfo.environment["QUARTZO_SOCKET"] ?? "/var/run/quartzo.sock"
    }

    private static let encoder = JSONEncoder()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .custom { decoder in
            let s = try decoder.singleValueContainer().decode(String.self)
            guard let date = parseDate(s) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "bad date \(s)"))
            }
            return date
        }
        return d
    }()

    private static let iso = ISO8601DateFormatter()

    static func parseDate(_ s: String) -> Date? {
        var base = s
        var fraction = 0.0
        if let dot = s.firstIndex(of: "."),
           let zone = s[dot...].firstIndex(where: { $0 == "Z" || $0 == "+" || $0 == "-" }) {
            fraction = Double("0" + s[dot..<zone]) ?? 0
            base = String(s[..<dot] + s[zone...])
        }
        return iso.date(from: base)?.addingTimeInterval(fraction)
    }

    static func call(_ request: Request) throws -> Status {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw ClientError.daemonDown }
        defer { close(fd) }

        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        let tvSize = socklen_t(MemoryLayout<timeval>.size)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, tvSize)
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, tvSize)
        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let path = Array(socketPath.utf8CString)
        guard path.count <= MemoryLayout.size(ofValue: addr.sun_path) else { throw ClientError.daemonDown }
        withUnsafeMutableBytes(of: &addr.sun_path) { dst in
            path.withUnsafeBytes { dst.copyMemory(from: $0) }
        }
        let connected = withUnsafePointer(to: addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else { throw ClientError.daemonDown }

        var payload = try encoder.encode(request)
        payload.append(0x0A)
        try payload.withUnsafeBytes { raw in
            var offset = 0
            while offset < raw.count {
                let n = write(fd, raw.baseAddress! + offset, raw.count - offset)
                if n <= 0 { throw ClientError.protocolError("write failed") }
                offset += n
            }
        }

        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let n = read(fd, &buffer, buffer.count)
            if n < 0 { throw ClientError.protocolError("read failed") }
            if n == 0 { break }
            data.append(contentsOf: buffer[0..<n])
            if buffer[0..<n].contains(0x0A) { break }
        }
        let line = data.prefix { $0 != 0x0A }
        let response: Response
        do {
            response = try decoder.decode(Response.self, from: line)
        } catch {
            throw ClientError.protocolError(error.localizedDescription)
        }
        if !response.ok { throw ClientError.server(response.error ?? "unknown error") }
        guard let status = response.status else { throw ClientError.protocolError("missing status") }
        return status
    }
}
