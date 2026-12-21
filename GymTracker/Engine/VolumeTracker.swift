import Foundation

nonisolated enum VolumeBand: Hashable, Sendable {
    case low, ok, high

    var label: String {
        switch self {
        case .low: "Under minimum"
        case .ok: "In range"
        case .high: "High"
        }
    }

    /// Short form for chart annotations, where colour alone would carry the band.
    var shortLabel: String {
        switch self {
        case .low: "low"
        case .ok: ""
        case .high: "high"
        }
    }
}

nonisolated struct VolumeSet: Hashable, Sendable {
    var muscles: [MuscleWeight]
    var isWarmup: Bool = false
}

/// Weekly hard sets per muscle, with evidence-based bands (DESIGN.md §2.5).
nonisolated enum VolumeTracker {
    static let minimumWeeklySets = 10.0
    static let highWeeklySets = 20.0

    static func weeklyVolume(_ sets: [VolumeSet]) -> [Muscle: Double] {
        var totals: [Muscle: Double] = [:]
        for set in sets where !set.isWarmup {
            for mw in set.muscles {
                totals[mw.muscle, default: 0] += mw.weight
            }
        }
        return totals
    }

    static func band(_ sets: Double) -> VolumeBand {
        if sets < minimumWeeklySets { return .low }
        if sets > highWeeklySets { return .high }
        return .ok
    }
}

/// Hard sets per muscle in one calendar week.
nonisolated struct WeeklyVolume: Hashable, Sendable {
    var start: Date
    var sets: [Muscle: Double]
    /// The week `asOf` falls in: not over yet, so its count is still growing.
    var isCurrent: Bool
}

nonisolated struct DatedVolumeSet: Hashable, Sendable {
    var date: Date
    var set: VolumeSet
}

extension VolumeTracker {
    /// Hard sets per muscle for each of the last `weeks` calendar weeks, oldest first, the
    /// current week last. The same weeks the weekly review counts workouts in.
    nonisolated static func weeklyHistory(_ sets: [DatedVolumeSet], weeks: Int, asOf: Date,
                                          calendar: Calendar = .current) -> [WeeklyVolume] {
        func weekStart(_ date: Date) -> Date {
            calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        }
        let current = weekStart(asOf)
        var byWeek: [Date: [VolumeSet]] = [:]
        for dated in sets where dated.date <= asOf {
            byWeek[weekStart(dated.date), default: []].append(dated.set)
        }
        return (0..<max(1, weeks)).reversed().compactMap { back in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -back, to: current) else { return nil }
            return WeeklyVolume(start: start, sets: weeklyVolume(byWeek[start] ?? []), isCurrent: back == 0)
        }
    }

    /// Mean sets per week for `muscle` over the full weeks in `history` (the current week left
    /// out), counting only weeks from the first one the muscle was trained in.
    nonisolated static func averageOfFullWeeks(_ history: [WeeklyVolume], muscle: Muscle) -> Double? {
        let full = history.filter { !$0.isCurrent }
        guard let first = full.firstIndex(where: { ($0.sets[muscle] ?? 0) > 0 }) else { return nil }
        let counted = full[first...]
        return counted.map { $0.sets[muscle] ?? 0 }.reduce(0, +) / Double(counted.count)
    }
}
