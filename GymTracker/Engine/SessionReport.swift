import Foundation

/// A personal record a session set, of the three `PersonalRecords` keeps.
nonisolated enum RecordKind: String, CaseIterable, Sendable {
    case e1RM, weightInRange, repsAtTopWeight

    var label: String {
        switch self {
        case .e1RM: "Best estimated 1RM"
        case .weightInRange: "Heaviest in rep range"
        case .repsAtTopWeight: "Most reps at top weight"
        }
    }
}

/// One record this session broke: the set that broke it and the record it beat.
nonisolated struct NewRecord: Hashable, Sendable {
    var kind: RecordKind
    var set: PersonalRecords.Record
    var previous: PersonalRecords.Record

    /// A new top weight moves the "most reps at top weight" record too; it reads as what it is.
    var label: String {
        if kind == .repsAtTopWeight, set.weight > previous.weight { return "Heaviest weight lifted" }
        return kind.label
    }

    /// "105 kg (was 102.5 kg)" for e1RM, "100 kg × 8 (was 97.5 kg × 8)" for the set records.
    func text(formatWeight: (Double) -> String) -> String {
        switch kind {
        case .e1RM:
            return "\(formatWeight(set.e1RM ?? 0)) (was \(formatWeight(previous.e1RM ?? 0)))"
        case .weightInRange, .repsAtTopWeight:
            return "\(formatWeight(set.weight)) × \(set.reps) (was \(formatWeight(previous.weight)) × \(previous.reps))"
        }
    }
}

/// How one lift went in one session, against its own history.
nonisolated struct LiftReport: Hashable, Sendable {
    var name: String
    var verdict: Verdict
    var workingSets: Int
    /// Sum of weight × reps over working sets, in kg.
    var tonnage: Double
    /// The heaviest working set, most reps first on a tie.
    var topSet: LoggedSet?
    /// Best e1RM this session, and in the last earlier session that had one.
    var e1RM: Double?
    var previousE1RM: Double?
    var newRecords: [NewRecord]
    /// No earlier session of this lift had a working set: nothing to beat yet.
    var isFirstSession: Bool

    var e1RMChange: Double? {
        guard let e1RM, let previousE1RM else { return nil }
        return e1RM - previousE1RM
    }
}

/// What a finished workout did, shown once when it is finished (DESIGN.md §4, "After a workout").
/// Derived from the stored sets like every other number, so correcting a set corrects it.
nonisolated struct SessionReport: Hashable, Sendable {
    var lifts: [LiftReport]

    var workingSets: Int { lifts.map(\.workingSets).reduce(0, +) }
    var tonnage: Double { lifts.map(\.tonnage).reduce(0, +) }
    var records: [(lift: String, record: NewRecord)] {
        lifts.flatMap { lift in lift.newRecords.map { (lift.name, $0) } }
    }
    var progressedCount: Int { lifts.filter { $0.verdict == .progressed }.count }
    var missedCount: Int { lifts.filter { $0.verdict == .failed }.count }

    /// The one sentence the summary leads with.
    func headline(formatWeight: (Double) -> String) -> String {
        let counted = lifts.filter { $0.verdict != .incomplete }
        guard !counted.isEmpty else { return "Workout saved." }
        let records = self.records
        if let first = records.first {
            let lead = records.count == 1 ? "A personal record" : "\(records.count) personal records"
            if first.record.kind == .e1RM, let e1RM = first.record.set.e1RM {
                return "\(lead). \(first.lift) estimated 1RM up to \(formatWeight(e1RM))."
            }
            return "\(lead). \(first.lift): \(formatWeight(first.record.set.weight)) × \(first.record.set.reps)."
        }
        if counted.allSatisfy({ $0.isFirstSession }) {
            return "First session logged. Every lift has a starting point now."
        }
        if progressedCount == counted.count {
            return "Every lift hit the top of its range. Loads go up next time."
        }
        if progressedCount > 0 {
            return "\(progressedCount) of \(counted.count) lifts progressed. They go up next time."
        }
        if missedCount > 0 {
            return missedCount == counted.count
                ? "A hard day: every lift missed its range. Same weights next time."
                : "\(missedCount) of \(counted.count) lifts missed the range. Same weight next time for those."
        }
        return "Weights held. Chase the top of the range next time."
    }

    /// The report for one lift. `history` is every completed session of the lift, this one
    /// included, in any order; `sessionID` picks this one out. A record counts only when it beats
    /// one set in an earlier session, so a lift's first session, or its first set inside the rep
    /// range, is a starting point rather than a record.
    static func lift(name: String, config: ExerciseConfig, history: [SessionResult], sessionID: UUID) -> LiftReport? {
        guard let this = history.first(where: { $0.sessionID == sessionID }) else { return nil }
        let earlier = history.filter { $0.sessionID != sessionID && $0.date <= this.date }
        let working = this.sets.filter { !$0.isWarmup && $0.reps > 0 }
        let top = working.max { ($0.weight, $0.reps) < ($1.weight, $1.reps) }

        let before = PersonalRecords.compute(from: earlier, repRangeLow: config.repRangeLow, repRangeHigh: config.repRangeHigh)
        let after = PersonalRecords.compute(from: earlier + [this], repRangeLow: config.repRangeLow, repRangeHigh: config.repRangeHigh)
        var records: [NewRecord] = []
        func check(_ kind: RecordKind, _ path: KeyPath<PersonalRecords, PersonalRecords.Record?>) {
            // Ties go to the earlier set, so a record that now points at this session beat the old one.
            guard let now = after[keyPath: path], now.sessionID == sessionID,
                  let previous = before[keyPath: path] else { return }
            records.append(NewRecord(kind: kind, set: now, previous: previous))
        }
        check(.e1RM, \.bestE1RM)
        check(.weightInRange, \.bestInRepRange)
        check(.repsAtTopWeight, \.mostRepsAtTopWeight)

        let previousE1RM = earlier.sorted { $0.date < $1.date }.reversed().lazy.compactMap { OneRepMax.best(from: $0.sets) }.first
        return LiftReport(name: name,
                          verdict: ProgressionEngine.verdict(for: this.sets, config: config),
                          workingSets: working.count,
                          tonnage: working.reduce(0) { $0 + $1.weight * Double($1.reps) },
                          topSet: top,
                          e1RM: OneRepMax.best(from: this.sets),
                          previousE1RM: previousE1RM,
                          newRecords: records,
                          isFirstSession: !earlier.contains { ProgressionEngine.topWorkingWeight($0.sets) != nil })
    }
}
