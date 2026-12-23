import Foundation

/// A lift as a program plans it: what it trains, how many sets, and the rest after each.
nonisolated struct PlannedLift: Sendable, Equatable {
    var id: UUID
    var muscles: [MuscleWeight]
    var setCount: Int
    var restSeconds: Int
}

/// One program day: its lifts in order, and which of them are supersetted with the next.
nonisolated struct PlannedDay: Sendable, Equatable {
    var name: String
    var lifts: [PlannedLift]
    var supersetLinks: Set<UUID> = []
}

/// What a program adds up to (DESIGN.md §2.6): weekly hard sets per muscle, how often each
/// muscle is trained, and how long each session runs. Worked out from the program as it
/// stands, so it follows every edit, unlike a description written for the original.
nonisolated enum ProgramAnalysis {
    /// The muscles a program is judged on. Front delts, forearms, lower back and abs get plenty
    /// from the big lifts and are left out of the "under 10" list, though they show on the chart.
    static let majorMuscles: [Muscle] = [.chest, .lats, .upperBack, .sideDelt, .rearDelt,
                                         .biceps, .triceps, .quads, .hamstrings, .glutes, .calves]
    /// A working set, setting up included.
    static let secondsPerSet = 45.0
    /// General warm-up and ramp sets before the first lift.
    static let warmupMinutes = 5.0
    /// A day counts as training a muscle when it gives it at least this many weighted sets.
    static let setsToCountAsTrained = 1.0

    struct Day: Equatable, Sendable {
        var name: String
        var lifts: Int
        var sets: Int
        /// Rounded to 5 minutes.
        var minutes: Int
    }

    struct Result: Equatable, Sendable {
        var days: [Day]
        var sessionsPerWeek: Int
        /// Weighted sets per muscle in a week at `sessionsPerWeek`.
        var weeklySets: [Muscle: Double]
        /// Sessions a week that train each muscle.
        var frequency: [Muscle: Double]

        var low: [(muscle: Muscle, sets: Double)] {
            ProgramAnalysis.majorMuscles.compactMap { m in
                let sets = weeklySets[m] ?? 0
                return sets < VolumeTracker.minimumWeeklySets ? (m, sets) : nil
            }
        }

        var high: [(muscle: Muscle, sets: Double)] {
            Muscle.allCases.compactMap { m in
                let sets = weeklySets[m] ?? 0
                return sets > VolumeTracker.highWeeklySets ? (m, sets) : nil
            }
        }

        /// Major muscles trained under twice a week, that are trained at all.
        var onceAWeek: [Muscle] {
            ProgramAnalysis.majorMuscles.filter { m in
                let f = frequency[m] ?? 0
                return f > 0 && f < 1.5
            }
        }

        var minuteRange: ClosedRange<Int>? {
            let minutes = days.filter { $0.lifts > 0 }.map(\.minutes)
            guard let low = minutes.min(), let high = minutes.max() else { return nil }
            return low...high
        }

        static func == (a: Result, b: Result) -> Bool {
            a.days == b.days && a.sessionsPerWeek == b.sessionsPerWeek && a.weeklySets == b.weeklySets && a.frequency == b.frequency
        }
    }

    /// `sessionsPerWeek` nil means one session per day of the program.
    static func analyze(_ days: [PlannedDay], sessionsPerWeek: Int? = nil) -> Result {
        let perWeek = min(7, max(1, sessionsPerWeek ?? days.count))
        // One run through the days, scaled to the week: a four-day program done three times a
        // week gets three quarters of its sets in a week.
        let scale = days.isEmpty ? 0 : Double(perWeek) / Double(days.count)
        var weekly: [Muscle: Double] = [:]
        var frequency: [Muscle: Double] = [:]
        for day in days {
            var daySets: [Muscle: Double] = [:]
            for lift in day.lifts {
                for mw in lift.muscles { daySets[mw.muscle, default: 0] += mw.weight * Double(max(0, lift.setCount)) }
            }
            for (muscle, sets) in daySets {
                weekly[muscle, default: 0] += sets * scale
                if sets >= setsToCountAsTrained { frequency[muscle, default: 0] += scale }
            }
        }
        return Result(days: days.map(summarize), sessionsPerWeek: perWeek, weeklySets: weekly, frequency: frequency)
    }

    /// A day's lifts, sets and minutes. A superset round is the members' sets back to back,
    /// then the longest of their rests.
    static func summarize(_ day: PlannedDay) -> Day {
        let byID = Dictionary(day.lifts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seconds = 0.0
        for group in Superset.groups(order: day.lifts.map(\.id), links: day.supersetLinks) {
            let lifts = group.compactMap { byID[$0] }
            let rounds = lifts.map(\.setCount).max() ?? 0
            let rest = Double(Superset.restSeconds(lifts.map { RestRule.clamp($0.restSeconds) }))
            seconds += Double(lifts.reduce(0) { $0 + max(0, $1.setCount) }) * secondsPerSet + Double(rounds) * rest
        }
        let sets = day.lifts.reduce(0) { $0 + max(0, $1.setCount) }
        let minutes = day.lifts.isEmpty ? 0 : warmupMinutes + seconds / 60
        return Day(name: day.name, lifts: day.lifts.count, sets: sets, minutes: Int((minutes / 5).rounded()) * 5)
    }

    /// The program in a line: "4 days · about 55–65 min · every major muscle at 10–20 sets a week".
    static func headline(_ result: Result) -> String {
        var parts = [Units.count(result.days.count, "day")]
        if let range = result.minuteRange {
            parts.append(range.lowerBound == range.upperBound ? "about \(range.lowerBound) min"
                         : "about \(range.lowerBound)–\(range.upperBound) min")
        }
        let low = result.low
        if result.weeklySets.isEmpty {
            parts.append("no exercises yet")
        } else if low.isEmpty && result.high.isEmpty {
            parts.append("every major muscle at 10–20 sets a week")
        } else if low.count > 5 {
            parts.append("\(low.count) of \(majorMuscles.count) major muscles under 10 sets a week")
        } else if !low.isEmpty {
            parts.append("under 10 sets a week: " + low.map { $0.muscle.displayName.lowercased() }.formatted(.list(type: .and)))
        } else {
            parts.append("over 20 sets a week: " + result.high.map { $0.muscle.displayName.lowercased() }.formatted(.list(type: .and)))
        }
        return parts.joined(separator: " · ")
    }

    /// Sets to one decimal near the line, so 9.8 doesn't read as "10, under 10".
    static func setsText(_ sets: Double) -> String {
        Units.number(sets, maxFraction: sets >= 9 && sets < 10 ? 1 : 0)
    }

    /// One more set or two on a lift already in the program, to bring a muscle under 10 up.
    struct Suggestion: Equatable, Sendable {
        var liftID: UUID
        var fromSets: Int
        var toSets: Int
        /// The muscles it brings up, with their weekly sets before and after.
        var changes: [Change]

        struct Change: Equatable, Sendable {
            var muscle: Muscle
            var from: Double
            var to: Double
        }
    }

    /// The most a suggestion takes a lift to: past five sets in a row, a set's quality drops.
    static let maxSuggestedSets = 5

    /// For each major muscle under 10 that some lift trains as a primary mover, the lift that
    /// gains it the most per added set (the one on the most days), with just enough sets to
    /// reach 10, up to five. A muscle no lift trains directly needs an exercise, not a set,
    /// and gets none. One suggestion per lift.
    static func suggestions(_ days: [PlannedDay], sessionsPerWeek: Int? = nil) -> [Suggestion] {
        let result = analyze(days, sessionsPerWeek: sessionsPerWeek)
        let scale = days.isEmpty ? 0 : Double(result.sessionsPerWeek) / Double(days.count)
        var lifts: [UUID: PlannedLift] = [:]
        var appearances: [UUID: Int] = [:]
        var order: [UUID] = []
        for day in days {
            for lift in day.lifts {
                if lifts[lift.id] == nil { order.append(lift.id) }
                lifts[lift.id] = lift
                appearances[lift.id, default: 0] += 1
            }
        }
        var targets: [UUID: Int] = [:]
        for (muscle, sets) in result.low where sets > 0 {
            func gain(_ id: UUID) -> Double {
                let weight = lifts[id]?.muscles.first { $0.muscle == muscle }?.weight ?? 0
                return weight * Double(appearances[id] ?? 0) * scale
            }
            let candidates = order.filter { id in
                (lifts[id]?.muscles.contains { $0.muscle == muscle && $0.weight >= 1 } ?? false)
                    && (lifts[id]?.setCount ?? maxSuggestedSets) < maxSuggestedSets
            }
            guard let best = candidates.max(by: { a, b in
                gain(a) != gain(b) ? gain(a) < gain(b) : (lifts[a]?.setCount ?? 0) > (lifts[b]?.setCount ?? 0)
            }), gain(best) > 0, let lift = lifts[best] else { continue }
            let needed = Int(((VolumeTracker.minimumWeeklySets - sets) / gain(best)).rounded(.up))
            let to = min(maxSuggestedSets, max(targets[best] ?? lift.setCount, lift.setCount + needed))
            targets[best] = to
        }
        // A suggestion shows only the muscles it is there for, not the ones already in range.
        let lowMuscles = Set(result.low.map(\.muscle))
        return order.compactMap { id -> Suggestion? in
            guard let to = targets[id], let lift = lifts[id], to > lift.setCount else { return nil }
            let extra = Double(to - lift.setCount) * Double(appearances[id] ?? 0) * scale
            let changes = lift.muscles.filter { mw in mw.weight >= 1 && lowMuscles.contains(mw.muscle) }.map { mw -> Suggestion.Change in
                let from = result.weeklySets[mw.muscle] ?? 0
                return Suggestion.Change(muscle: mw.muscle, from: from, to: from + mw.weight * extra)
            }
            return Suggestion(liftID: id, fromSets: lift.setCount, toSets: to, changes: changes)
        }
    }

    /// What to know about the program, most useful first. Empty when there is nothing to say.
    static func notes(_ result: Result) -> [String] {
        guard !result.weeklySets.isEmpty else { return [] }
        var notes: [String] = []
        let untrained = result.low.filter { $0.sets == 0 }.map { $0.muscle.displayName.lowercased() }
        let short = result.low.filter { $0.sets > 0 }
        if !short.isEmpty {
            let list = short.map { "\($0.muscle.displayName.lowercased()) \(setsText($0.sets))" }
            notes.append("Under 10 hard sets a week: \(list.formatted(.list(type: .and))). Add a set to a lift that trains it, or an exercise, to bring it up.")
        }
        if !untrained.isEmpty {
            notes.append("No direct work for \(untrained.formatted(.list(type: .and))).")
        }
        if !result.high.isEmpty {
            let list = result.high.map { "\($0.muscle.displayName.lowercased()) \(Units.number($0.sets, maxFraction: 0))" }
            notes.append("Over 20 hard sets a week: \(list.formatted(.list(type: .and))). Past 20, sets add little and cost recovery.")
        }
        let once = result.onceAWeek.map { $0.displayName.lowercased() }
        if !once.isEmpty {
            notes.append("Trained once a week: \(once.formatted(.list(type: .and))). Two sessions a week spread the same sets out, so each one is fresher.")
        }
        if let longest = result.days.filter({ $0.minutes > 90 }).max(by: { $0.minutes < $1.minutes }) {
            notes.append("\(longest.name) runs about \(longest.minutes) minutes. Supersetting two isolation lifts, or moving one to a shorter day, trims it.")
        }
        return notes
    }
}
