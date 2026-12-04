import Foundation

enum ServiceError: LocalizedError {
    case missingDaemon
    case canceled
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .missingDaemon: "This build of Quartzo.app does not include its background service."
        case .canceled: "Canceled."
        case .failed(let message): message
        }
    }
}

enum Service {
    static var bundledDaemon: URL? {
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/quartzo")
        return FileManager.default.isExecutableFile(atPath: url.path) ? url : nil
    }

    static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
    }

    static func install() async throws { try await runAsAdmin("install", reason: "install its background service") }
    static func uninstall() async throws { try await runAsAdmin("uninstall", reason: "remove its background service") }

    private static func runAsAdmin(_ argument: String, reason: String) async throws {
        guard let daemon = bundledDaemon else { throw ServiceError.missingDaemon }
        let shell = "'\(daemon.path.replacingOccurrences(of: "'", with: "'\\''"))' \(argument)"
        let script = "do shell script \"\(escape(shell))\" with administrator privileges with prompt \"Quartzo needs your password to \(reason).\""

        try await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script]
            let stderr = Pipe()
            process.standardError = stderr
            process.standardOutput = Pipe()
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus != 0 else { return }

            let output = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            if output.contains("-128") { throw ServiceError.canceled }
            var message = output.trimmingCharacters(in: .whitespacesAndNewlines)
            if let range = message.range(of: "error: ", options: .backwards) { message = String(message[range.upperBound...]) }
            if let paren = message.range(of: " (", options: .backwards) { message = String(message[..<paren.lowerBound]) }
            throw ServiceError.failed(message.isEmpty ? "The command failed." : message)
        }.value
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }
}
