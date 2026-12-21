import SwiftUI

/// "Deload · stalled 3 sessions": what the engine decided and how long the lift has been stuck.
struct StallBadge: View {
    var action: StallAction
    var streak: Int

    private var text: String {
        streak > 0 ? "\(action.label) · stalled \(streak) session\(streak == 1 ? "" : "s")" : action.label
    }

    var body: some View {
        Label(text, systemImage: action.systemImage)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(.orange.opacity(0.2), in: Capsule())
            .foregroundStyle(.orange)
            .accessibilityLabel(text)
    }
}

struct MacroProgressRow: View {
    var label: String
    var eaten: Double
    var target: Double
    var unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                Spacer()
                Text("\(Units.number(eaten, maxFraction: 0)) / \(Units.number(target, maxFraction: 0)) \(unit)")
                    .monospacedDigit().foregroundStyle(.secondary)
            }
            ProgressView(value: min(eaten, target), total: max(target, 1))
        }
    }
}
