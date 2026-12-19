import SwiftUI
import QuitterCore

/// The signature floating Liquid Glass control at the bottom of the panel.
///
/// With a selection it offers Quit Selected; with nothing selected it offers
/// Quit All. Holding Option turns either into its Force Quit form (label,
/// icon, color, tooltip, and VoiceOver value change together). During an
/// action the same glass morphs into progress, then into a compact result.
/// Confirmation happens inline, in the same surface.
struct ActionSurface: View {
    @Environment(AppModel.self) private var model
    @Environment(\.motion) private var motion
    @Namespace private var glass

    let optionHeld: Bool
    let visibleApps: [RunningApplication]
    @Binding var reviewingAttention: Bool

    private let height: CGFloat = 32

    private enum Mode: Equatable {
        case idle, confirming, running, result
    }

    private var mode: Mode {
        if model.pendingConfirmation?.host == .panel { return .confirming }
        if let run = model.actions.bulkRun { return run.isRunning ? .running : .result }
        return .idle
    }

    var body: some View {
        GlassEffectContainer(spacing: 6) {
            Group {
                switch mode {
                case .idle: idle
                case .confirming: confirming
                case .running: running
                case .result: result
                }
            }
            .animation(motion.standard, value: mode)
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
        .padding(.top, 4)
    }

    // MARK: Idle

    private var idle: some View {
        let selected = model.applications.selectedApps
        let quittingAll = selected.isEmpty
        let count = quittingAll ? model.quitAllCount : selected.count
        let descriptor = PrimaryActionDescriptor.resolve(optionHeld: optionHeld)
        let title = quittingAll
            ? (descriptor.isDestructive ? "Force Quit All" : "Quit All")
            : descriptor.title
        let symbol = quittingAll
            ? (descriptor.isDestructive ? "xmark.octagon.fill" : "rectangle.stack.badge.minus")
            : (descriptor.isDestructive ? "xmark.octagon.fill" : "xmark.app.fill")
        let help = quittingAll
            ? (descriptor.isDestructive
                ? "Force quit every app except protected and kept-open ones. Unsaved changes will be lost."
                : "Ask every app to quit\(model.settings.settings.quitAllSparesFrontmost ? " except the one in front" : ""). Each can save your work first. Hold Option to force quit.")
            : descriptor.help
        let enabled = count > 0 && !model.actions.isBulkBusy
        let tint: Color? = enabled ? (descriptor.isDestructive ? Theme.destructive : Theme.accent) : nil

        return HStack(spacing: 6) {
            Button {
                if quittingAll {
                    model.requestQuitAll(force: descriptor.isDestructive, trigger: .popover, host: .panel)
                } else {
                    model.request(descriptor.action, targets: selected, trigger: .popover, host: .panel)
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: symbol)
                        .contentTransition(.symbolEffect(.replace))
                    Text(count > 0 || !quittingAll ? title : "Nothing to Quit")
                        .contentTransition(.opacity)
                    if count > 0 {
                        Text("\(count)")
                            .monospacedDigit()
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(.white.opacity(0.24), in: Capsule())
                            .accessibilityHidden(true)
                    }
                }
                .font(.callout.weight(.semibold))
                .foregroundStyle(enabled ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
            .surfaceGlass(Capsule(), tint: tint, interactive: enabled)
            .glassEffectID("primary", in: glass)
            .help(help)
            .accessibilityLabel(title)
            .accessibilityValue("\(count == 1 ? "1 app" : "\(count) apps"). \(descriptor.accessibilityValue)")

            Menu {
                if !quittingAll {
                    Button("Quit All Apps…", systemImage: "rectangle.stack.badge.minus") {
                        model.requestQuitAll(trigger: .popover, host: .panel)
                    }
                    .disabled(model.quitAllCount == 0 || model.actions.isBulkBusy)
                }
                Button("Hide Selected", systemImage: "eye.slash") {
                    model.request(.hide, targets: selected, trigger: .popover, host: .panel)
                }
                .disabled(selected.isEmpty || model.actions.isBulkBusy)
                Button("Force Quit Selected…", systemImage: "xmark.octagon.fill", role: .destructive) {
                    model.request(.forceQuit, targets: selected, trigger: .popover, host: .panel)
                }
                .disabled(selected.isEmpty || model.actions.isBulkBusy)
                Divider()
                Button("Select All", systemImage: "checklist") { model.applications.selectAll(in: visibleApps) }
                Button("Clear Selection", systemImage: "xmark.circle") { model.applications.clearSelection() }
                    .disabled(selected.isEmpty)
                Divider()
                Button("Open Control Room", systemImage: "macwindow") {
                    model.statusItem?.closePanel()
                    model.windows.openControlRoom()
                }
            } label: {
                Image(systemName: "ellipsis")
                    .accessibilityLabel("More actions")
                    .font(.callout.weight(.semibold))
                    .frame(width: height, height: height)
                    .contentShape(Circle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .surfaceGlass(Circle(), interactive: true)
            .glassEffectID("secondary", in: glass)
            .help("More actions")
        }
    }

    // MARK: Confirming

    @ViewBuilder
    private var confirming: some View {
        if let pending = model.pendingConfirmation {
            let destructive = pending.action == .forceQuit
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Image(systemName: destructive ? "exclamationmark.triangle.fill" : "rectangle.stack.badge.minus")
                        .foregroundStyle(destructive ? Theme.destructive : Theme.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(pending.title).font(.callout.weight(.semibold))
                        Text(pending.message).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
                HStack {
                    Spacer()
                    Button("Cancel", role: .cancel) { model.cancelPending() }
                        .keyboardShortcut(.cancelAction)
                    Button(pending.confirmTitle, role: destructive ? .destructive : nil) { model.confirmPending() }
                        .keyboardShortcut(.defaultAction)
                        .tint(destructive ? Theme.destructive : Theme.accent)
                        .buttonStyle(.borderedProminent)
                }
                .controlSize(.regular)
            }
            .padding(11)
            .surfaceGlass(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .glassEffectID("primary", in: glass)
        }
    }

    // MARK: Running

    @ViewBuilder
    private var running: some View {
        if let run = model.actions.bulkRun {
            HStack(spacing: 8) {
                ProgressView(value: Double(run.resolvedCount), total: Double(max(run.total, 1)))
                    .progressViewStyle(.circular)
                    .controlSize(.mini)
                Text(run.progressTitle)
                    .font(.callout.weight(.medium))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Spacer(minLength: 0)
                if run.phase == .submitting {
                    Button("Cancel") { model.actions.cancelBulk() }
                        .buttonStyle(.borderless)
                        .font(.callout)
                        .help("Stop sending quit requests that haven’t gone out yet")
                }
            }
            .padding(.horizontal, 14)
            .frame(height: height)
            .surfaceGlass(Capsule())
            .glassEffectID("primary", in: glass)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(run.progressTitle)
        }
    }

    // MARK: Result

    @ViewBuilder
    private var result: some View {
        if let run = model.actions.bulkRun {
            let summary = run.summary
            HStack(spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: summary.isClean ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(summary.isClean ? Theme.accent : Theme.warning)
                        .symbolEffect(.bounce, options: .nonRepeating, value: motion.reduced ? 0 : run.resolvedCount)
                    Text(summary.phrases.joined(separator: " · "))
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
                    if summary.needsAttention > 0 {
                        Button(reviewingAttention ? "All" : "Review") {
                            withAnimation(motion.standard) { reviewingAttention.toggle() }
                        }
                        .buttonStyle(.borderless)
                        .font(.callout)
                        .help(reviewingAttention ? "Show every app again" : "Show only the apps that didn’t quit")
                    }
                }
                .padding(.horizontal, 13)
                .frame(height: height)
                .surfaceGlass(Capsule())
                .glassEffectID("primary", in: glass)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(summary.phrases.joined(separator: ", "))

                Button {
                    reviewingAttention = false
                    model.actions.dismissResult()
                } label: {
                    Image(systemName: "checkmark")
                        .font(.callout.weight(.semibold))
                        .frame(width: height, height: height)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .surfaceGlass(Circle(), interactive: true)
                .glassEffectID("secondary", in: glass)
                .help("Done")
                .accessibilityLabel("Done")
                .keyboardShortcut(.defaultAction)
            }
        }
    }
}
