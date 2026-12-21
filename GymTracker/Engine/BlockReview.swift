import Foundation

/// Which way something moved between the start and the end of the block.
nonisolated enum BlockDirection: String, Sendable {
    case up, level, down
}

/// A number at the start of the block and at its end.
nonisolated struct BlockChange: Hashable, Sendable {
    var from: DatedValue
    var to: DatedValue
    var change: Double { to.value - from.value }
    var percent: Double? { from.value > 0 ? change / from.value * 100 : nil }
}

nonisolated struct BlockLift: Hashable, Sendable {
    var name: String
    /// Best e1RM in the block's first four weeks against the best in its last four.
    var e1RM: BlockChange
    var direction: BlockDirection
}

/// The last twelve weeks in one place: did the lifts go up, and what did bodyweight and waist do
/// meanwhile (DESIGN.md §4, "Last 12 weeks"). The weekly review answers "is this week on track";
/// this answers "is the training working", which a week is too short to show.
///
/// Each lift's first four weeks are compared with its last four, best e1RM against best e1RM, so
/// one good or bad day at either end does not decide it, and the two are about two months apart.
nonisolated struct BlockReview: Hashable, Sendable {
    static let weeks = 12
    /// Days at each end of the block that a lift's start and end values are taken from.
    static let endDays = 28
    /// A lift whose e1RM moved less than this, either way, over the block is level. Twelve weeks
    /// of training that work show well above it; e1RM day-to-day noise sits below it.
    static let levelPercent = 2.0

    var start: Date
    var end: Date
    var sessions: Int
    var weeklyTarget: Int
    /// Climbing first, then level, then down; within each, by size of change.
    var lifts: [BlockLift]
    /// Trend bodyweight, so a heavy morning at either end does not decide it.
    var bodyweight: BlockChange?
    /// Tape readings as taken: the earliest in the first four weeks, the latest in the last four.
    var waist: BlockChange?

    var averagePerWeek: Double { Double(sessions) / Double(Self.weeks) }
    var liftsUp: Int { lifts.filter { $0.direction == .up }.count }
    var liftsDown: Int { lifts.filter { $0.direction == .down }.count }

    /// "Stronger on 4 of 6 lifts", or what stands in for it when no lift spans the block.
    var headline: String {
        guard !lifts.isEmpty else { return "No lift was trained at both ends of the 12 weeks" }
        if liftsUp == lifts.count { return lifts.count == 1 ? "Stronger on your lift" : "Stronger on all \(lifts.count) lifts" }
        if liftsUp == 0 { return liftsDown == 0 ? "Lifts held level" : "No lift is up on 12 weeks ago" }
        return "Stronger on \(liftsUp) of \(lifts.count) lifts"
    }

    /// The block ending at `asOf`, or nil when training began less than eight weeks before it:
    /// with no history at the start there is nothing to compare.
    static func compute(sessionDates: [Date], weeklyTarget: Int, lifts: [(name: String, e1RM: [DatedValue])],
                        weights: [DatedValue], waist: [DatedValue], asOf: Date,
                        calendar: Calendar = .current) -> BlockReview? {
        guard let start = calendar.date(byAdding: .day, value: -weeks * 7, to: asOf),
              let startEnds = calendar.date(byAdding: .day, value: endDays, to: start),
              let endBegins = calendar.date(byAdding: .day, value: -endDays, to: asOf),
              let first = sessionDates.min(), first <= startEnds else { return nil }

        let sessions = sessionDates.filter { $0 > start && $0 <= asOf }.count

        let liftChanges: [BlockLift] = lifts.compactMap { lift in
            let early = lift.e1RM.filter { $0.date > start && $0.date <= startEnds }
            let late = lift.e1RM.filter { $0.date > endBegins && $0.date <= asOf }
            guard let from = early.max(by: { $0.value < $1.value }),
                  let to = late.max(by: { $0.value < $1.value }) else { return nil }
            let change = BlockChange(from: from, to: to)
            let percent = change.percent ?? 0
            let direction: BlockDirection = percent >= levelPercent ? .up : (percent <= -levelPercent ? .down : .level)
            return BlockLift(name: lift.name, e1RM: change, direction: direction)
        }
        .sorted { a, b in
            let order: [BlockDirection: Int] = [.up: 0, .level: 1, .down: 2]
            if a.direction != b.direction { return order[a.direction]! < order[b.direction]! }
            return abs(a.e1RM.percent ?? 0) > abs(b.e1RM.percent ?? 0)
        }

        return BlockReview(start: start, end: asOf, sessions: sessions, weeklyTarget: weeklyTarget, lifts: liftChanges,
                           bodyweight: bodyweightChange(weights, start: start, startEnds: startEnds, endBegins: endBegins, asOf: asOf),
                           waist: readingChange(waist, start: start, startEnds: startEnds, endBegins: endBegins, asOf: asOf))
    }

    /// Trend at the first weigh-in of the block against the trend at the last, each within its
    /// four weeks. The trend runs over every weigh-in, so the first point already carries history.
    static func bodyweightChange(_ weights: [DatedValue], start: Date, startEnds: Date, endBegins: Date, asOf: Date) -> BlockChange? {
        let trend = NutritionEngine.trend(weights.filter { $0.date <= asOf })
        guard let from = trend.first(where: { $0.date > start }), from.date <= startEnds,
              let to = trend.last, to.date > endBegins, to.date > from.date else { return nil }
        return BlockChange(from: from, to: to)
    }

    static func readingChange(_ readings: [DatedValue], start: Date, startEnds: Date, endBegins: Date, asOf: Date) -> BlockChange? {
        let sorted = readings.sorted { $0.date < $1.date }
        guard let from = sorted.first(where: { $0.date > start && $0.date <= startEnds }),
              let to = sorted.last(where: { $0.date > endBegins && $0.date <= asOf }) else { return nil }
        return BlockChange(from: from, to: to)
    }
}
