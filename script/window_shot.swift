// Captures only Quitter-owned windows (never the rest of the screen).
// Usage: window_shot <out-prefix> [owner-name]
import CoreGraphics
import Foundation
let prefix = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "shot"
let owner = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "Quitter"
let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
var n = 0
for w in info where (w[kCGWindowOwnerName as String] as? String) == owner {
    let bounds = w[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
    guard (bounds["Width"] ?? 0) > 60, (bounds["Height"] ?? 0) > 60, let id = w[kCGWindowNumber as String] as? Int else { continue }
    let name = (w[kCGWindowName as String] as? String) ?? ""
    let out = "\(prefix)-\(n).png"
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    p.arguments = ["-x", "-o", "-l\(id)", out]
    try? p.run(); p.waitUntilExit()
    print("\(out)\tlayer=\(w[kCGWindowLayer as String] ?? "")\t\(Int(bounds["Width"] ?? 0))x\(Int(bounds["Height"] ?? 0))\t\(name)")
    n += 1
}
