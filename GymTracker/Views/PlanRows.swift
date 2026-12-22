import SwiftUI

/// "Deload · stalled 3 sessions": what the engine decided and how long the lift has been stuck.
struct StallBadge: View {
    var action: StallAction
    var streak: Int

    private var text: String {
        streak > 0 ? "\(action.label) · stalled \(Units.count(streak, "session"))" : action.label
    }

    var body: some View {
        Label(text, systemImage: action.systemImage)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(.orange.opacity(0.2), in: Capsule())
            .foregroundStyle(.orange)
            // Wraps rather than truncates where a stacked row gives it less room.
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(text)
    }
}
