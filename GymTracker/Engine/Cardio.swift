import Foundation

/// Cardio logging (DESIGN.md §2.8): what kind, how long, how hard, and optionally how far.
nonisolated enum CardioKind: String, CaseIterable, Codable, Sendable {
    case run, walk, cycle, row, swim, elliptical, stairs, hiit, other

    var label: String {
        switch self {
        case .run: "Run"
        case .walk: "Walk"
        case .cycle: "Cycle"
        case .row: "Row"
        case .swim: "Swim"
        case .elliptical: "Elliptical"
        case .stairs: "Stair climber"
        case .hiit: "Intervals / HIIT"
        case .other: "Other"
        }
    }

    var systemImage: String {
        switch self {
        case .run: "figure.run"
        case .walk: "figure.walk"
        case .cycle: "figure.outdoor.cycle"
        case .row: "figure.rower"
        case .swim: "figure.pool.swim"
        case .elliptical: "figure.elliptical"
        case .stairs: "figure.stair.stepper"
        case .hiit: "figure.highintensity.intervaltraining"
        case .other: "figure.mixed.cardio"
        }
    }

    /// Whether a distance means something for it, so the form asks for one.
    var hasDistance: Bool {
        switch self {
        case .run, .walk, .cycle, .row, .swim: true
        case .elliptical, .stairs, .hiit, .other: false
        }
    }

    /// Pace reads as time per distance on foot and in the water, speed on a bike.
    var showsSpeed: Bool { self == .cycle }

    /// The effort it most often is, the form's starting choice.
    var usualEffort: CardioEffort {
        switch self {
        case .walk: .easy
        case .hiit: .hard
        default: .moderate
        }
    }
}

/// How hard, by the talk test: a lifter has no reliable zones without a lab test, but can
/// always tell whether they could hold a conversation.
nonisolated enum CardioEffort: String, CaseIterable, Codable, Sendable {
    case easy, moderate, hard

    var label: String {
        switch self {
        case .easy: "Easy"
        case .moderate: "Moderate"
        case .hard: "Hard"
        }
    }

    var talkTest: String {
        switch self {
        case .easy: "Could chat in full sentences"
        case .moderate: "A few words at a time"
        case .hard: "No talking: intervals, races, all-out"
        }
    }

    /// Minutes as the activity guidelines count them: a vigorous minute counts as two moderate
    /// ones (WHO 2020: 150–300 moderate or 75–150 vigorous minutes a week). Easy cardio that
    /// still raises the breathing, like a brisk walk, counts as moderate there.
    var guidelineWeight: Double { self == .hard ? 2 : 1 }
}

/// One cardio session, as the engine reads it.
nonisolated struct CardioSession: Sendable, Equatable {
    var date: Date
    var kind: CardioKind
    var minutes: Double
    var distanceKm: Double?
    var effort: CardioEffort
}

nonisolated enum CardioRule {
    /// WHO's weekly minimum, in moderate-equivalent minutes.
    static let weeklyGuidelineMinutes = 150.0
    /// Hard minutes a week past which cardio starts to cost leg strength and size alongside
    /// lifting (Wilson 2012: the interference grows with frequency and duration; running more
    /// than cycling). A soft line, said once, not a limit.
    static let interferenceHardMinutes = 90.0

    struct Week: Equatable {
        var sessions: Int
        var minutes: Double
        var hardMinutes: Double
        /// Moderate-equivalent minutes, for the guideline.
        var guidelineMinutes: Double
        var distanceKm: Double
    }

    /// The seven days ending `now` (today and the six before it).
    static func week(_ sessions: [CardioSession], now: Date = .now, calendar: Calendar = .current) -> Week {
        let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) ?? now
        let recent = sessions.filter { $0.date >= start && $0.date <= now }
        return Week(sessions: recent.count,
                    minutes: recent.reduce(0) { $0 + $1.minutes },
                    hardMinutes: recent.filter { $0.effort == .hard }.reduce(0) { $0 + $1.minutes },
                    guidelineMinutes: recent.reduce(0) { $0 + $1.minutes * $1.effort.guidelineWeight },
                    distanceKm: recent.compactMap(\.distanceKm).reduce(0, +))
    }

    /// Minutes per km (or per mile), for a run, walk, row or swim. Nil without a distance.
    static func pace(minutes: Double, distanceKm: Double?, metric: Bool) -> Double? {
        guard let distanceKm, distanceKm > 0, minutes > 0 else { return nil }
        let distance = metric ? distanceKm : distanceKm / Units.kmPerMile
        return minutes / distance
    }

    /// Km/h or mph, for a ride.
    static func speed(minutes: Double, distanceKm: Double?, metric: Bool) -> Double? {
        guard let distanceKm, distanceKm > 0, minutes > 0 else { return nil }
        let distance = metric ? distanceKm : distanceKm / Units.kmPerMile
        return distance / (minutes / 60)
    }

    /// "5:30" for 5.5 minutes.
    static func clock(minutes: Double) -> String {
        let seconds = Int((minutes * 60).rounded())
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// The line for a session: "32 min · 5.2 km · 6:09 /km".
    static func summary(_ session: CardioSession, metric: Bool) -> String {
        var parts = ["\(Units.number(session.minutes, maxFraction: 0)) min"]
        if let km = session.distanceKm, km > 0 {
            let distance = metric ? km : km / Units.kmPerMile
            parts.append("\(Units.number(distance, maxFraction: 2)) \(metric ? "km" : "mi")")
            if session.kind.showsSpeed, let speed = speed(minutes: session.minutes, distanceKm: km, metric: metric) {
                parts.append("\(Units.number(speed, maxFraction: 1)) \(metric ? "km/h" : "mph")")
            } else if let pace = pace(minutes: session.minutes, distanceKm: km, metric: metric) {
                parts.append("\(clock(minutes: pace)) /\(metric ? "km" : "mi")")
            }
        }
        return parts.joined(separator: " · ")
    }
}
