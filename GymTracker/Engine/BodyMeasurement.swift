import Foundation

/// Where a tape measurement is taken. Stored by raw string (an enum attribute with a default
/// crashes SwiftData's migration; see UserSettings.repStyleRaw).
nonisolated enum MeasurementSite: String, CaseIterable, Identifiable, Sendable {
    case waist, hips, chest, upperArm, thigh, neck

    var id: String { rawValue }

    var label: String {
        switch self {
        case .waist: "Waist"
        case .hips: "Hips"
        case .chest: "Chest"
        case .upperArm: "Upper arm"
        case .thigh: "Thigh"
        case .neck: "Neck"
        }
    }

    /// Where to put the tape, so each week's number is taken the same way. Convention, not a study.
    var hint: String {
        switch self {
        case .waist: "At the navel, relaxed, after breathing out"
        case .hips: "Widest point of the buttocks, feet together"
        case .chest: "Across the nipples, arms down, after breathing out"
        case .upperArm: "Biggest point, flexed, same arm each time"
        case .thigh: "Midway hip to knee, standing, same leg each time"
        case .neck: "Just below the Adam's apple"
        }
    }
}

/// A measurement's latest value and how it has moved (DESIGN.md §3.6).
nonisolated struct MeasurementChange: Hashable, Sendable {
    var latest: DatedValue
    /// Latest minus the comparison value, in cm; nil without one.
    var change: Double?
    /// The date the change is measured from.
    var from: Date?
}

nonisolated enum MeasurementTrend {
    static let windowDays = 28
    /// A site newer than the window compares with its first reading once it is this old.
    static let minimumSpanDays = 14

    /// The change over `windowDays` before the latest reading: from the last reading at or before
    /// that point, or, for a site measured for less time than that, from its first reading two or
    /// more weeks back. Tape readings are taken weekly at most and are not smoothed.
    static func change(_ points: [DatedValue], windowDays: Int = windowDays) -> MeasurementChange? {
        let sorted = points.sorted { $0.date < $1.date }
        guard let latest = sorted.last else { return nil }
        let cutoff = latest.date.addingTimeInterval(-Double(windowDays) * 86_400)
        let baseline = NutritionEngine.value(in: sorted, atOrBefore: cutoff)
            ?? sorted.first.flatMap { latest.date.timeIntervalSince($0.date) >= Double(minimumSpanDays) * 86_400 ? $0 : nil }
        return MeasurementChange(latest: latest, change: baseline.map { latest.value - $0.value }, from: baseline?.date)
    }

    /// Trend bodyweight change, kg, over the same dates as `change`, so the two read side by side
    /// ("weight +1.0 kg, waist +0.3 cm"). Nil without a trend value at both ends.
    static func weightChange(over change: MeasurementChange, trend: [DatedValue]) -> Double? {
        guard let from = change.from,
              let start = NutritionEngine.value(in: trend, atOrBefore: from),
              let end = NutritionEngine.value(in: trend, atOrBefore: change.latest.date),
              end.date > start.date else { return nil }
        return end.value - start.value
    }
}
