import SwiftUI
import QuitterCore

/// An application's real icon. Decorative for VoiceOver; the row carries the name.
struct AppIconView: View {
    let image: NSImage
    var size: CGFloat = 28

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A row status such as "Hidden" or "Needs Attention": always an icon plus
/// text, never color alone.
struct StatusLabel: View {
    let status: RowStatus
    var compact = false

    var body: some View {
        Label {
            Text(status.title)
        } icon: {
            Image(systemName: status.systemImage)
                .imageScale(.small)
                .font(status == .active ? .system(size: 6) : nil)
        }
        .labelStyle(.titleAndIcon)
        .font(compact ? .caption : .callout)
        .foregroundStyle(color)
        .lineLimit(1)
    }

    private var color: Color {
        switch status {
        case .needsAttention: Theme.warning
        case .active: Theme.accent
        case .quitting: .secondary
        default: .secondary
        }
    }
}
