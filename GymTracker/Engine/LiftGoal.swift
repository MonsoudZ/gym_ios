import Foundation

/// A lifter's target on one lift, as a set they want to do: "100 kg × 5". Progress toward it is
/// measured on estimated 1RM, so a heavier triple and a lighter set of eight both count; it is
/// met only when a working set actually reaches the weight for the reps.
nonisolated struct LiftGoal: Hashable, Sendable {
    static let repsRange = 1...20

    var weightKg: Double
    var reps: Int

    /// The goal as an e1RM. Nil past 10 reps, where Epley is not trusted (OneRepMax); such a
    /// goal can still be met, it just has no projection.
    var e1RM: Double? { OneRepMax.epley(weight: weightKg, reps: reps) }

    /// The first working set, oldest first, that reached the goal: at least the weight, at
    /// least the reps.
    func firstMet(in history: [SessionResult]) -> Date? {
        history.sorted { $0.date < $1.date }.first { session in
            session.sets.contains { !$0.isWarmup && $0.weight >= weightKg - 1e-9 && $0.reps >= reps }
        }?.date
    }
}

/// Where a goal stands and, at the lift's recent rate, roughly when it would be reached.
nonisolated struct GoalStatus: Hashable, Sendable {
    enum Outcome: Hashable, Sendable {
        /// A working set reached it.
        case met(Date)
        /// e1RM is rising; at that rate the goal's e1RM is this many weeks away.
        case onTrack(weeks: Double, date: Date)
        /// e1RM is flat or falling over the window, or the goal is more than two years out.
        case notClimbing
        /// Fewer than three sessions over three weeks in the window: no rate to project with.
        case needsHistory
        /// A goal over 10 reps has no e1RM to project toward.
        case noProjection
    }

    var goal: LiftGoal
    var outcome: Outcome
    /// Best e1RM over the last four weeks: a deload or one bad day does not knock it back.
    var currentE1RM: Double?
    /// e1RM change per week over the window, by least squares.
    var ratePerWeek: Double?

    /// Current e1RM as a fraction of the goal's, 0–1.
    var progress: Double? {
        guard let currentE1RM, let target = goal.e1RM, target > 0 else { return nil }
        return min(1, max(0, currentE1RM / target))
    }

    var remaining: Double? {
        guard let currentE1RM, let target = goal.e1RM else { return nil }
        return max(0, target - currentE1RM)
    }

    /// One line for the lift's screen and the review.
    func text(formatWeight: (Double) -> String) -> String {
        switch outcome {
        case .met(let date):
            return "Reached on \(date.formatted(.dateTime.day().month(.abbreviated).year())). Set the next one."
        case .onTrack(let weeks, _) where weeks <= 0:
            return "Your estimated 1RM is already there. The next heavy session is the test."
        case .onTrack(let weeks, let date):
            let rate = ratePerWeek.map { " (\($0 >= 0 ? "+" : "")\(formatWeight($0))/week)" } ?? ""
            let when = weeks < 1.5 ? "within a couple of weeks" : "in about \(Int(weeks.rounded())) weeks, around \(date.formatted(.dateTime.day().month(.abbreviated)))"
            return "At your last 12 weeks' rate\(rate), \(when). Gains slow as you get stronger, so read it as a best case."
        case .notClimbing:
            return "Estimated 1RM isn't climbing over the last 12 weeks, so there is no date to project. Stalls are handled on the Today tab."
        case .needsHistory:
            return "A projection needs three sessions spread over three weeks."
        case .noProjection:
            return "Goals over 10 reps can't be projected from estimated 1RM; it is met when a set reaches it."
        }
    }
}

nonisolated enum GoalProjection {
    static let windowDays = 84
    static let currentWindowDays = 28
    static let minimumPoints = 3
    static let minimumSpanDays = 21
    static let maximumWeeks = 104.0

    /// Least-squares slope of `points` in value per week, over those inside the window ending at
    /// `asOf`. Nil with fewer than `minimumPoints` or a span under `minimumSpanDays`.
    static func weeklyRate(_ points: [DatedValue], asOf: Date, windowDays: Int = windowDays) -> Double? {
        let start = asOf.addingTimeInterval(-Double(windowDays) * 86_400)
        let inWindow = points.filter { $0.date > start && $0.date <= asOf }
        guard inWindow.count >= minimumPoints,
              let first = inWindow.map(\.date).min(), let last = inWindow.map(\.date).max(),
              last.timeIntervalSince(first) >= Double(minimumSpanDays) * 86_400 else { return nil }
        let xs = inWindow.map { $0.date.timeIntervalSince(first) / (7 * 86_400) }
        let ys = inWindow.map(\.value)
        let n = Double(xs.count)
        let meanX = xs.reduce(0, +) / n, meanY = ys.reduce(0, +) / n
        var sxy = 0.0, sxx = 0.0
        for (x, y) in zip(xs, ys) {
            sxy += (x - meanX) * (y - meanY)
            sxx += (x - meanX) * (x - meanX)
        }
        return sxx > 0 ? sxy / sxx : nil
    }

    /// `history` is the lift's completed sessions; the e1RM points come from it.
    static func status(goal: LiftGoal, history: [SessionResult], asOf: Date) -> GoalStatus {
        let points = history.sorted { $0.date < $1.date }.compactMap { result in
            OneRepMax.best(from: result.sets).map { DatedValue(date: result.date, value: $0) }
        }.filter { $0.date <= asOf }
        let recentStart = asOf.addingTimeInterval(-Double(currentWindowDays) * 86_400)
        let current = points.filter { $0.date > recentStart }.map(\.value).max() ?? points.last?.value
        let rate = weeklyRate(points, asOf: asOf)
        var status = GoalStatus(goal: goal, outcome: .needsHistory, currentE1RM: current, ratePerWeek: rate)

        if let met = goal.firstMet(in: history.filter { $0.date <= asOf }) {
            status.outcome = .met(met)
        } else if let target = goal.e1RM {
            if let current, current >= target {
                // The e1RM is there but no set has hit the weight for the reps yet: the next
                // heavy session is the test.
                status.outcome = .onTrack(weeks: 0, date: asOf)
            } else if let rate, let current {
                let weeks = (target - current) / rate
                status.outcome = rate > 0 && weeks <= maximumWeeks
                    ? .onTrack(weeks: weeks, date: asOf.addingTimeInterval(weeks * 7 * 86_400))
                    : .notClimbing
            }
        } else {
            status.outcome = .noProjection
        }
        return status
    }
}
