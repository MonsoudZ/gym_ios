import Foundation

/// Workouts in one calendar week.
nonisolated struct WeekCount: Hashable, Sendable {
    var start: Date
    var sessions: Int
    var isCurrent: Bool
}

/// Which way a lift is heading over the last four weeks.
nonisolated enum LiftTrend: String, CaseIterable, Sendable {
    case climbing, holding, stalled, new

    var label: String {
        switch self {
        case .climbing: "Climbing"
        case .holding: "Holding"
        case .stalled: "Stalled"
        case .new: "New"
        }
    }

    /// Stalled lifts first: they are what the lifter should look at.
    var sortOrder: Int {
        switch self {
        case .stalled: 0
        case .climbing: 1
        case .holding: 2
        case .new: 3
        }
    }

    var systemImage: String {
        switch self {
        case .climbing: "arrow.up.right"
        case .holding: "arrow.right"
        case .stalled: "exclamationmark.triangle"
        case .new: "sparkles"
        }
    }
}

nonisolated struct LiftStatusInput: Hashable, Sendable {
    var name: String
    /// Best e1RM per session, oldest first.
    var e1RM: [DatedValue]
    /// Whether the engine has called a stall on the lift (its prescription carries a stall action).
    var isStalled: Bool
    var lastTrained: Date
}

nonisolated struct LiftStatus: Hashable, Sendable {
    var name: String
    var trend: LiftTrend
    /// e1RM change over the comparison window, kg, and as a percent of where it started.
    var change: Double?
    var changePercent: Double?
}

nonisolated struct NutritionDay: Hashable, Sendable {
    var date: Date
    var kcal: Double
    var protein: Double
}

nonisolated struct NutritionAdherence: Hashable, Sendable {
    var loggedDays: Int
    var averageKcal: Double
    var averageProtein: Double
    var kcalTarget: Double
    var proteinTarget: Double
    /// Logged days on which protein reached 90% of its target.
    var proteinDaysHit: Int

    var proteinFraction: Double { proteinTarget > 0 ? averageProtein / proteinTarget : 0 }
    var kcalFraction: Double { kcalTarget > 0 ? averageKcal / kcalTarget : 0 }
}

nonisolated struct ReviewNote: Hashable, Sendable {
    enum Kind: String, Sendable { case inactive, consistency, protein, bodyweight, stalled, onTrack }
    var kind: Kind
    var text: String
    var isConcern: Bool { kind != .onTrack }
}

/// The week in one place: did the training happen, are the lifts moving, and are bodyweight and
/// protein where the goal needs them (DESIGN.md §4, "Weekly review"). Nothing here changes a
/// prescription or a target; it reads what the engines already decided and says which part of
/// the week most needs attention.
nonisolated struct TrainingReview: Hashable, Sendable {
    /// Below this share of the protein target, averaged over the week, the review says so.
    static let proteinShortfall = 0.9
    static let minimumNutritionDays = 4
    static let inactiveDays = 10
    static let liftWindowDays = 28
    /// A lift whose e1RM rose by at least this share over the window is climbing.
    static let climbingPercent = 0.5

    var weeks: [WeekCount]
    var weeklyTarget: Int
    /// Calendar weeks in a row at or over the target, counting this week once it gets there.
    var streakWeeks: Int
    var daysSinceLastSession: Int?
    var lifts: [LiftStatus]
    var bodyweightRate: Double?
    var goalRate: Double
    var nutrition: NutritionAdherence?
    var notes: [ReviewNote]

    var currentWeek: WeekCount? { weeks.last }
    var lastFullWeek: WeekCount? { weeks.dropLast().last }
    var headline: String { notes.first?.text ?? "Log a workout to start the review." }

    func count(_ trend: LiftTrend) -> Int { lifts.filter { $0.trend == trend }.count }

    static func compute(sessionDates: [Date],
                        weeklyTarget: Int,
                        lifts: [LiftStatusInput],
                        bodyweightRate: Double?,
                        goalRate: Double,
                        nutritionDays: [NutritionDay],
                        kcalTarget: Double,
                        proteinTarget: Double,
                        asOf: Date,
                        weeksShown: Int = 8,
                        calendar: Calendar = .current) -> TrainingReview {
        let past = sessionDates.filter { $0 <= asOf }
        let currentStart = calendar.dateInterval(of: .weekOfYear, for: asOf)?.start ?? calendar.startOfDay(for: asOf)
        func weekStart(_ date: Date) -> Date { calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date) }
        var byWeek: [Date: Int] = [:]
        for date in past { byWeek[weekStart(date), default: 0] += 1 }

        let weeks: [WeekCount] = (0..<max(1, weeksShown)).reversed().compactMap { back in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -back, to: currentStart) else { return nil }
            return WeekCount(start: start, sessions: byWeek[start] ?? 0, isCurrent: back == 0)
        }

        // Full weeks back from last week, then this week once it has reached the target.
        var streak = 0
        if weeklyTarget > 0, let earliest = past.min() {
            var back = 1
            while let start = calendar.date(byAdding: .weekOfYear, value: -back, to: currentStart),
                  start >= weekStart(earliest), (byWeek[start] ?? 0) >= weeklyTarget {
                streak += 1
                back += 1
            }
            if (byWeek[currentStart] ?? 0) >= weeklyTarget { streak += 1 }
        }

        let daysSince = past.max().map { calendar.dateComponents([.day], from: calendar.startOfDay(for: $0), to: calendar.startOfDay(for: asOf)).day ?? 0 }

        let statuses = liftStatuses(lifts, asOf: asOf)
        let nutrition = adherence(nutritionDays, kcalTarget: kcalTarget, proteinTarget: proteinTarget, asOf: asOf, calendar: calendar)

        var review = TrainingReview(weeks: weeks, weeklyTarget: weeklyTarget, streakWeeks: streak,
                                    daysSinceLastSession: daysSince, lifts: statuses,
                                    bodyweightRate: bodyweightRate, goalRate: goalRate, nutrition: nutrition, notes: [])
        review.notes = notes(for: review, firstSession: past.min(), calendar: calendar)
        return review
    }

    /// Lifts trained in the last four weeks. A lift's change runs from its e1RM four weeks before
    /// its latest session, or, for a lift younger than that, from its first session two or more
    /// weeks back; with neither it is new.
    static func liftStatuses(_ lifts: [LiftStatusInput], asOf: Date) -> [LiftStatus] {
        let windowStart = asOf.addingTimeInterval(-Double(liftWindowDays) * 86_400)
        return lifts.filter { $0.lastTrained > windowStart && $0.lastTrained <= asOf }.map { lift in
            let points = lift.e1RM.filter { $0.date <= asOf }
            var status = LiftStatus(name: lift.name, trend: .new)
            if let latest = points.last {
                let cutoff = latest.date.addingTimeInterval(-Double(liftWindowDays) * 86_400)
                let baseline = NutritionEngine.value(in: points, atOrBefore: cutoff)
                    ?? points.first.flatMap { latest.date.timeIntervalSince($0.date) >= 14 * 86_400 ? $0 : nil }
                if let baseline, baseline.value > 0 {
                    status.change = latest.value - baseline.value
                    status.changePercent = (latest.value - baseline.value) / baseline.value * 100
                }
            }
            if lift.isStalled {
                status.trend = .stalled
            } else if let percent = status.changePercent {
                status.trend = percent >= climbingPercent ? .climbing : .holding
            }
            return status
        }
        .sorted { ($0.trend.sortOrder, $0.name) < ($1.trend.sortOrder, $1.name) }
    }

    /// The last seven complete days, today left out because it is still being logged.
    static func adherence(_ days: [NutritionDay], kcalTarget: Double, proteinTarget: Double,
                          asOf: Date, calendar: Calendar) -> NutritionAdherence? {
        let today = calendar.startOfDay(for: asOf)
        guard let weekAgo = calendar.date(byAdding: .day, value: -7, to: today) else { return nil }
        var byDay: [Date: (kcal: Double, protein: Double)] = [:]
        for day in days {
            let start = calendar.startOfDay(for: day.date)
            guard start >= weekAgo, start < today else { continue }
            byDay[start, default: (0, 0)].kcal += day.kcal
            byDay[start, default: (0, 0)].protein += day.protein
        }
        let logged = byDay.values.filter { $0.kcal > 0 }
        guard !logged.isEmpty else { return nil }
        let n = Double(logged.count)
        return NutritionAdherence(loggedDays: logged.count,
                                  averageKcal: logged.map(\.kcal).reduce(0, +) / n,
                                  averageProtein: logged.map(\.protein).reduce(0, +) / n,
                                  kcalTarget: kcalTarget, proteinTarget: proteinTarget,
                                  proteinDaysHit: logged.filter { $0.protein >= proteinTarget * proteinShortfall }.count)
    }

    /// Concerns first, most important first: showing up, then protein, then bodyweight against
    /// the goal, then stalls (which the Today tab already acts on). With none, one line on what
    /// went well.
    static func notes(for review: TrainingReview, firstSession: Date?, calendar: Calendar) -> [ReviewNote] {
        var notes: [ReviewNote] = []
        guard let firstSession else { return [] }

        if let days = review.daysSinceLastSession, days >= inactiveDays {
            notes.append(ReviewNote(kind: .inactive, text: "No workout in \(days) days. Today's plan picks up where you left off."))
        } else if review.weeklyTarget > 0, let last = review.lastFullWeek,
                  firstSession < last.start, last.sessions < review.weeklyTarget {
            notes.append(ReviewNote(kind: .consistency,
                                    text: "Last week: \(last.sessions) of \(review.weeklyTarget) workouts. Showing up is what the rest of the plan depends on."))
        }

        if let food = review.nutrition, food.loggedDays >= minimumNutritionDays, food.proteinTarget > 0,
           food.proteinFraction < proteinShortfall {
            notes.append(ReviewNote(kind: .protein,
                                    text: "Protein averaged \(Units.number(food.averageProtein, maxFraction: 0)) g a day against \(Units.number(food.proteinTarget, maxFraction: 0)) g (\(Units.number(food.proteinFraction * 100, maxFraction: 0))%). For building muscle it is the nutrition number that matters most."))
        }

        if let rate = review.bodyweightRate, abs(rate - review.goalRate) > NutritionEngine.holdBandPercent {
            notes.append(ReviewNote(kind: .bodyweight,
                                    text: "Bodyweight trend is \(signed(rate))%/week, \(rate > review.goalRate ? "above" : "below") the \(signed(review.goalRate))% goal. The weekly check on the Nutrition tab adjusts calories for it."))
        }

        let stalled = review.lifts.filter { $0.trend == .stalled }.map(\.name)
        if !stalled.isEmpty {
            let names = stalled.count <= 2 ? stalled.joined(separator: " and ") : "\(stalled[0]), \(stalled[1]) and \(stalled.count - 2) more"
            notes.append(ReviewNote(kind: .stalled,
                                    text: "Stalled: \(names). Today's plan already prescribes the fix for each."))
        }

        if notes.isEmpty {
            var parts: [String] = []
            if review.weeklyTarget > 0, let last = review.lastFullWeek, firstSession < last.start {
                parts.append("\(last.sessions) of \(review.weeklyTarget) workouts last week")
            }
            let climbing = review.count(.climbing)
            if climbing > 0 { parts.append("\(climbing) lift\(climbing == 1 ? "" : "s") climbing") }
            if review.streakWeeks >= 2 { parts.append("\(review.streakWeeks) weeks in a row on target") }
            notes.append(ReviewNote(kind: .onTrack, text: parts.isEmpty ? "On track. Keep logging and the review fills in." : "On track: \(parts.joined(separator: ", "))."))
        }
        return notes
    }

    private static func signed(_ value: Double) -> String {
        "\(value >= 0 ? "+" : "−")\(Units.number(abs(value), maxFraction: 2))"
    }
}

