import Foundation

/// The result of loading a persisted value.
public struct LoadResult<Value: Sendable>: Sendable {
    public var value: Value
    /// True when the file existed but could not be decoded, so defaults were used.
    public var recoveredFromCorruption: Bool
    /// Where the unreadable file was moved, when that succeeded.
    public var quarantinedTo: URL?
}

/// A small Codable file store with atomic writes and corruption quarantine.
///
/// A file that fails to decode is renamed to `<name>.corrupt-<timestamp>.json`
/// (preserved for inspection) and safe defaults are returned, so bad data can
/// never stop Quitter from launching.
public struct JSONFileStore<Value: Codable & Sendable>: Sendable {
    public let url: URL
    public let defaultValue: @Sendable () -> Value

    public init(url: URL, defaultValue: @escaping @Sendable () -> Value) {
        self.url = url
        self.defaultValue = defaultValue
    }

    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    public func load() -> LoadResult<Value> {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else {
            return LoadResult(value: defaultValue(), recoveredFromCorruption: false, quarantinedTo: nil)
        }
        do {
            let data = try Data(contentsOf: url)
            let value = try Self.makeDecoder().decode(Value.self, from: data)
            return LoadResult(value: value, recoveredFromCorruption: false, quarantinedTo: nil)
        } catch {
            return LoadResult(value: defaultValue(), recoveredFromCorruption: true, quarantinedTo: quarantine())
        }
    }

    public func save(_ value: Value) throws {
        let data = try Self.makeEncoder().encode(value)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic])
    }

    private func quarantine() -> URL? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stem = url.deletingPathExtension().lastPathComponent
        var target = url.deletingLastPathComponent()
            .appendingPathComponent("\(stem).corrupt-\(formatter.string(from: .now)).json")
        var n = 1
        while FileManager.default.fileExists(atPath: target.path) {
            n += 1
            target = url.deletingLastPathComponent()
                .appendingPathComponent("\(stem).corrupt-\(formatter.string(from: .now))-\(n).json")
        }
        do {
            try FileManager.default.moveItem(at: url, to: target)
            return target
        } catch {
            // Could not move it aside; leave it and continue with defaults.
            // The next successful save replaces it atomically.
            return nil
        }
    }
}
