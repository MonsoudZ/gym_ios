import SwiftUI

/// The day's food against its targets: calories as a ring with what is left in the middle,
/// the macros beside it as bars. Stacked at the accessibility text sizes.
struct IntakeSummary: View {
    struct Macro: Identifiable {
        var name: String
        var eaten: Double
        var target: Double
        var id: String { name }
    }

    var kcalEaten: Double
    var kcalTarget: Double
    var macros: [Macro]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title3) private var ringSize: CGFloat = 104

    private var left: Double { kcalTarget - kcalEaten }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 20))
        layout {
            ring
            VStack(alignment: .leading, spacing: 10) {
                ForEach(macros) { MacroBar(macro: $0) }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 6)
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(Color(.tertiarySystemFill), lineWidth: 10)
            Circle()
                .trim(from: 0, to: min(kcalEaten / max(kcalTarget, 1), 1))
                .stroke(left < 0 ? Color.orange : Color.accentColor, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(Units.number(abs(left), maxFraction: 0))
                    .font(.title3.weight(.semibold).monospacedDigit())
                Text(left < 0 ? "kcal over" : "kcal left")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .padding(12)
        }
        .frame(width: ringSize, height: ringSize)
        .animation(.snappy, value: kcalEaten)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Calories")
        .accessibilityValue("\(Units.number(kcalEaten, maxFraction: 0)) of \(Units.number(kcalTarget, maxFraction: 0)) kcal, \(Units.number(abs(left), maxFraction: 0)) \(left < 0 ? "over" : "left")")
    }
}

private struct MacroBar: View {
    var macro: IntakeSummary.Macro

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(macro.name).font(.subheadline)
                Spacer(minLength: 4)
                Text("\(Units.number(macro.eaten, maxFraction: 0)) / \(Units.number(macro.target, maxFraction: 0)) g")
                    .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            ProgressView(value: min(macro.eaten, macro.target), total: max(macro.target, 1))
        }
        .accessibilityElement(children: .combine)
    }
}
