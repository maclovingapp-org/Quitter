import AppKit
import Observation

/// Supplies app icons. Running apps use the icon macOS already loaded for them;
/// apps that are not running (Keep Open and Auto Quit rules) load theirs off the
/// main thread and are cached. A generic app icon covers missing metadata.
@Observable
final class IconService {
    /// Icons for apps that are not running. Observed, so rows update when a load finishes.
    private var loaded: [String: NSImage] = [:]
    /// Icons of running apps, filled during rendering, so deliberately not observed.
    @ObservationIgnored private var running: [String: NSImage] = [:]
    @ObservationIgnored private var inFlight: Set<String> = []

    static let genericAppIcon: NSImage = NSWorkspace.shared.icon(for: .application)

    /// Icon for a running process.
    func icon(pid: Int32, bundleURL: URL?) -> NSImage {
        let key = bundleURL?.path ?? "pid:\(pid)"
        if let cached = running[key] { return cached }
        if let image = NSRunningApplication(processIdentifier: pid)?.icon {
            running[key] = image
            return image
        }
        if let bundleURL { return icon(bundlePath: bundleURL.path, bundleIdentifier: nil) }
        return Self.genericAppIcon
    }

    /// Icon for an app that may not be running, loaded asynchronously.
    func icon(bundlePath: String?, bundleIdentifier: String?) -> NSImage {
        let key = bundlePath ?? bundleIdentifier.map { "bundle:\($0)" } ?? "generic"
        if let cached = loaded[key] ?? running[key] { return cached }
        guard !inFlight.contains(key) else { return Self.genericAppIcon }
        inFlight.insert(key)
        Task.detached(priority: .utility) { [weak self] in
            var path = bundlePath
            if path.map({ !FileManager.default.fileExists(atPath: $0) }) ?? true, let bundleIdentifier {
                path = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)?.path
            }
            let cgImage: CGImage? = path.flatMap { path in
                let image = NSWorkspace.shared.icon(forFile: path)
                var rect = NSRect(x: 0, y: 0, width: 64, height: 64)
                return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
            }
            await MainActor.run {
                guard let self else { return }
                self.inFlight.remove(key)
                self.loaded[key] = cgImage.map { NSImage(cgImage: $0, size: NSSize(width: 32, height: 32)) } ?? Self.genericAppIcon
            }
        }
        return Self.genericAppIcon
    }
}
