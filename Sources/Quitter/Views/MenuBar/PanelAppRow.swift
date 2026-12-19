import SwiftUI
import QuitterCore

/// One compact app row in the menu-bar panel.
///
/// The checkbox only changes selection. The icon and name bring the app
/// forward. State sits on the trailing edge; on hover or keyboard focus it
/// gives way to quick actions, which are also in the context menu and the
/// VoiceOver actions, so nothing is hover-only.
struct PanelAppRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.motion) private var motion
    let app: RunningApplication
    let isSelected: Bool
    let isFocused: Bool
    let onToggle: () -> Void

    @State private var isHovered = false

    var body: some View {
        let status = model.status(for: app)
        let protected = model.classifier.protection(of: app) != nil
        let attention = model.actions.attention[app.id]
        let selectable = SelectionReconciler.isSelectable(app, classifier: model.classifier) && !protected

        HStack(spacing: 8) {
            Toggle(isOn: Binding(get: { isSelected }, set: { _ in onToggle() })) { EmptyView() }
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .labelsHidden()
                .disabled(!selectable)
                .help(protected ? "\(app.displayName) is protected and can’t be quit" : (isSelected ? "Deselect" : "Select"))

            Button {
                model.actions.activate(app)
                model.statusItem?.closePanel()
            } label: {
                HStack(spacing: 7) {
                    AppIconView(image: model.icon(for: app), size: 18)
                    Text(app.displayName)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .help("Bring \(app.displayName) forward")

            if attention != nil {
                attentionActions
            } else if isHovered || isFocused {
                quickActions(protected: protected)
                    .transition(.opacity)
            } else if let status {
                StatusLabel(status: status, compact: true)
            } else if app.activation == .accessory {
                Text("Menu bar").font(.caption).foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 7)
        .frame(height: 28)
        .background(rowBackground, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .padding(.vertical, 1)
        .onHover { hovering in
            withAnimation(motion.quick) { isHovered = hovering }
        }
        .contextMenu {
            AppContextMenu(app: app, trigger: .popover, host: .panel)
        }
        // One element per row: name, then selection and state, with every row
        // action available from the VoiceOver actions menu.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.displayName)
        .accessibilityValue(accessibilityValue(status: status, attention: attention))
        .accessibilityHint(selectable ? "Toggles selection. Use actions to bring it forward, hide, or quit." : "Use actions to bring it forward.")
        .accessibilityAddTraits(isSelected ? [.isToggle, .isSelected] : .isToggle)
        .accessibilityAction { if selectable { onToggle() } }
        .accessibilityAction(named: "Bring Forward") {
            model.actions.activate(app)
            model.statusItem?.closePanel()
        }
        .accessibilityActions {
            if model.classifier.canHide(app) {
                Button(app.isHidden ? "Unhide" : "Hide") {
                    if app.isHidden { model.actions.unhide(app) } else { model.actions.hide(app, trigger: .popover) }
                }
            }
            if !protected {
                Button(attention == nil ? "Quit" : "Retry Quit") { model.actions.quit(app, trigger: .popover) }
                Button("Force Quit") { model.requestForceQuit(app, trigger: .popover, host: .panel) }
            }
        }
    }

    private var rowBackground: AnyShapeStyle {
        if isSelected { return AnyShapeStyle(Theme.accent.opacity(0.15)) }
        if isHovered { return AnyShapeStyle(.quaternary.opacity(0.7)) }
        return AnyShapeStyle(.clear)
    }

    private func quickActions(protected: Bool) -> some View {
        HStack(spacing: 0) {
            if model.classifier.canHide(app) {
                Button {
                    if app.isHidden { model.actions.unhide(app) } else { model.actions.hide(app, trigger: .popover) }
                } label: {
                    Image(systemName: app.isHidden ? "eye" : "eye.slash")
                        .frame(width: 22, height: 22)
                }
                .help(app.isHidden ? "Unhide \(app.displayName)" : "Hide \(app.displayName)")
                .accessibilityLabel(app.isHidden ? "Unhide" : "Hide")
            }
            if !protected {
                Button {
                    model.actions.quit(app, trigger: .popover)
                } label: {
                    Image(systemName: "xmark.app")
                        .frame(width: 22, height: 22)
                }
                .help("Quit \(app.displayName)")
                .accessibilityLabel("Quit")
                .disabled(model.actions.pending.contains(app.id))
            }
        }
        .buttonStyle(.borderless)
        .imageScale(.small)
        .foregroundStyle(.secondary)
    }

    private var attentionActions: some View {
        HStack(spacing: 2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.warning)
                .imageScale(.small)
                .help(model.actions.attention[app.id] ?? "Needs Attention")
                .accessibilityHidden(true)
            Button {
                model.actions.quit(app, trigger: .popover)
            } label: {
                Image(systemName: "arrow.clockwise").frame(width: 22, height: 22)
            }
            .help("Retry Quit — ask \(app.displayName) to quit again")
            Button {
                model.requestForceQuit(app, trigger: .popover, host: .panel)
            } label: {
                Image(systemName: "xmark.octagon.fill").frame(width: 22, height: 22)
            }
            .foregroundStyle(Theme.destructive)
            .help("Force Quit \(app.displayName). Unsaved changes will be lost.")
        }
        .buttonStyle(.borderless)
        .imageScale(.small)
    }

    private func accessibilityValue(status: RowStatus?, attention: String?) -> String {
        var parts: [String] = [isSelected ? "Selected" : "Not selected"]
        if model.classifier.protection(of: app) != nil && status != .protected { parts.append("Protected") }
        if let status { parts.append(status.title) }
        if let attention { parts.append(attention) }
        return parts.joined(separator: ", ")
    }
}
