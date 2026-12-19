import Foundation
import os

/// Local diagnostic logging: unified logging plus a small capped file in
/// Application Support that "Reveal Logs" opens. Records app names and outcomes
/// only — never window titles, documents, or other app content.
nonisolated enum DiagnosticLog {
    private static let logger = Logger(subsystem: "com.macloving.quitter", category: "app")
    private static let queue = DispatchQueue(label: "com.macloving.quitter.log", qos: .utility)
    private static let maxBytes = 512 * 1024

    static func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
        append("INFO  " + message)
    }

    static func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
        append("ERROR " + message)
    }

    private static func append(_ line: String) {
        let stamp = Date.now.formatted(.iso8601)
        let data = Data("\(stamp) \(line)\n".utf8)
        queue.async {
            let url = Paths.logFile
            let fm = FileManager.default
            try? fm.createDirectory(at: Paths.logsDirectory, withIntermediateDirectories: true)
            if let size = (try? fm.attributesOfItem(atPath: url.path)[.size] as? Int), size > maxBytes {
                let previous = Paths.logsDirectory.appendingPathComponent("Quitter.previous.log")
                try? fm.removeItem(at: previous)
                try? fm.moveItem(at: url, to: previous)
            }
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: url, options: .atomic)
            }
        }
    }
}
