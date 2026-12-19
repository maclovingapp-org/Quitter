import SwiftUI

/// Animation choices that honor both the system Reduce Motion setting and
/// Quitter's own "Reduce nonessential animation" preference.
struct Motion {
    var reduced: Bool

    /// Spatial changes: row insertion, the action surface morph.
    var standard: Animation? { reduced ? .easeOut(duration: 0.12) : .smooth(duration: 0.32, extraBounce: 0) }
    /// Small responses like selection.
    var quick: Animation? { reduced ? nil : .snappy(duration: 0.18) }
    /// Row transitions: a short fade when motion is reduced.
    var rowTransition: AnyTransition { reduced ? .opacity : .opacity.combined(with: .move(edge: .top)) }
}

private struct MotionKey: EnvironmentKey {
    static let defaultValue = Motion(reduced: false)
}

extension EnvironmentValues {
    var motion: Motion {
        get { self[MotionKey.self] }
        set { self[MotionKey.self] = newValue }
    }
}

/// Resolves `Motion` from the system setting plus the app preference.
struct MotionResolver: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    var appReduceMotion: Bool

    func body(content: Content) -> some View {
        content.environment(\.motion, Motion(reduced: systemReduceMotion || appReduceMotion))
    }
}

extension View {
    func resolvesMotion(appPreference: Bool) -> some View {
        modifier(MotionResolver(appReduceMotion: appPreference))
    }
}
