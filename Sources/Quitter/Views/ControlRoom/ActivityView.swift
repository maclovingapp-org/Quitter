import SwiftUI
import QuitterCore

/// Activity: a short, local history of what Quitter did.
struct ActivityView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmingClear = false

    var body: some View {
        let sessions = model.activity.sessions
        Group {
            if sessions.isEmpty {
                ContentUnavailableView {
                    Label("No activity yet", systemImage: "clock")
                } description: {
                    Text("Quits, hides, and Auto Quit results appear here. History stays on this Mac.")
                }
            } else {
                List {
                    ForEach(groupedByDay(sessions), id: \.day) { group in
                        Section(group.day.formatted(.dateTime.weekday(.wide).month().day())) {
                            ForEach(group.sessions) { session in
                                ActivitySessionRow(session: session)
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .navigationTitle("Activity")
        .navigationSubtitle(sessions.isEmpty ? "" : (sessions.count == 1 ? "1 action" : "\(sessions.count) actions"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Clear History…", systemImage: "trash") { confirmingClear = true }
                    .disabled(sessions.isEmpty)
                    .help("Delete the activity history on this Mac")
            }
        }
        .confirmationDialog("Clear activity history?", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("Clear History", role: .destructive) { model.activity.clear() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes every recorded action from this Mac. It can’t be undone.")
        }
    }

    private func groupedByDay(_ sessions: [ActivitySession]) -> [(day: Date, sessions: [ActivitySession])] {
        let calendar = Calendar.current
        var order: [Date] = []
        var buckets: [Date: [ActivitySession]] = [:]
        for session in sessions {
            let day = calendar.startOfDay(for: session.date)
            if buckets[day] == nil { order.append(day) }
            buckets[day, default: []].append(session)
        }
        return order.map { ($0, buckets[$0] ?? []) }
    }
}

private struct ActivitySessionRow: View {
    let session: ActivitySession
    @State private var expanded = false

    var body: some View {
        let summary = session.summary
        DisclosureGroup(isExpanded: $expanded) {
            ForEach(session.entries) { entry in
                HStack {
                    Text(entry.name)
                    Spacer()
                    Label(outcomeText(entry), systemImage: icon(for: entry.outcome))
                        .foregroundStyle(entry.outcome.needsAttention ? AnyShapeStyle(Theme.warning) : AnyShapeStyle(.secondary))
                        .font(.callout)
                }
                .accessibilityElement(children: .combine)
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: summary.isClean ? "checkmark.circle" : "exclamationmark.triangle")
                    .foregroundStyle(summary.isClean ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.warning))
                    .frame(width: 20)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(session.action.title) · \(session.entries.count == 1 ? session.entries[0].name : "\(session.entries.count) apps")")
                    Text("\(session.trigger.title) · \(summary.phrases.joined(separator: ", "))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(session.date.formatted(date: .omitted, time: .shortened))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func outcomeText(_ entry: ActivityEntry) -> String {
        if entry.outcome == .skipped, let reason = entry.skipReason { return "Skipped — \(reason.title)" }
        return entry.outcome.title
    }

    private func icon(for outcome: ActionOutcome) -> String {
        switch outcome {
        case .quit, .forceQuit: "checkmark"
        case .hidden: "eye.slash"
        case .skipped: "arrow.uturn.right"
        case .cancelled: "xmark"
        case .stillRunning: "exclamationmark.triangle"
        case .failed: "exclamationmark.octagon"
        }
    }
}
