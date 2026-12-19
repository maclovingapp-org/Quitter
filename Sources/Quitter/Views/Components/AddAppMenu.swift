import AppKit
import SwiftUI
import QuitterCore
import UniformTypeIdentifiers

/// "Add App" menu: pick a running app, or choose any app from disk.
struct AddAppMenu: View {
    @Environment(AppModel.self) private var model
    var title: String = "Add App"
    /// Bundle identifiers already covered, shown as disabled.
    var excluded: Set<String>
    var onPick: (AppReference) -> Void

    var body: some View {
        Menu {
            let running = model.applications.listedApps
                .filter { model.classifier.protection(of: $0) == nil && $0.bundleIdentifier != nil }
                .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
            if !running.isEmpty {
                Section("Running Apps") {
                    ForEach(running) { app in
                        Button {
                            if let ref = AppReference(app) { onPick(ref) }
                        } label: {
                            Label {
                                Text(app.displayName)
                            } icon: {
                                Image(nsImage: resized(model.icon(for: app)))
                            }
                        }
                        .disabled(excluded.contains(app.bundleIdentifier ?? ""))
                    }
                }
            }
            Divider()
            Button("Choose from Applications…", action: chooseFromDisk)
        } label: {
            Label(title, systemImage: "plus")
        }
        .fixedSize()
    }

    private func resized(_ image: NSImage) -> NSImage {
        let copy = image.copy() as? NSImage ?? image
        copy.size = NSSize(width: 16, height: 16)
        return copy
    }

    private func chooseFromDisk() {
        let panel = NSOpenPanel()
        panel.title = "Choose an App"
        panel.prompt = "Add"
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        NSApp.activate()
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let ref = AppReference(bundleURL: url), model.classifier.selfBundleIdentifier != ref.bundleIdentifier,
               !ApplicationClassifier.protectedBundleIdentifiers.contains(ref.bundleIdentifier) {
                onPick(ref)
            }
        }
    }
}
