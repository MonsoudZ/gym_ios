import Foundation
import SwiftData

/// Builds the weekly review and the post-workout report from what is stored, with the same
/// inputs the Today plan uses, so a lift the review calls stalled is one the plan is acting on.
enum ReviewService {
    /// Each exercise's session history, keyed by name: one fetch per exercise, shared by the
    /// weekly review and the 12-week one on a screen that shows both.
    static func histories(_ exercises: [Exercise]) -> [String: [SessionResult]] {
        Dictionary(exercises.map { ($0.name, $0.sessionResults()) }, uniquingKeysWith: { first, _ in first })
    }

    static func review(settings: UserSettings, programs: [Program], exercises: [Exercise],
                       completed: [WorkoutSession], weights: [BodyweightEntry], intake: [IntakeEntry],
                       histories: [String: [SessionResult]]? = nil, asOf: Date = .now) -> TrainingReview {
        let volume = PlanService.averageWeeklyVolume(completedSessions: completed, asOf: asOf)
        let liftCutoff = asOf.addingTimeInterval(-Double(TrainingReview.liftWindowDays) * 86_400)
        var lifts: [LiftStatusInput] = []
        for exercise in exercises {
            let history = histories?[exercise.name] ?? exercise.sessionResults()
            guard let last = history.last(where: { ProgressionEngine.topWorkingWeight($0.sets) != nil }),
                  last.date > liftCutoff else { continue }
            let stalled = PlanService.prescription(for: exercise, readiness: nil, weeklyVolume: volume,
                                                   metric: settings.usesMetric).stallAction != nil
            lifts.append(LiftStatusInput(name: exercise.name, e1RM: e1RMPoints(history), isStalled: stalled, lastTrained: last.date))
        }
        let snapshot = NutritionService.snapshot(settings: settings, weights: weights, intake: intake, asOf: asOf)
        return TrainingReview.compute(sessionDates: completed.map(\.date),
                                      weeklyTarget: settings.weeklyTarget(in: programs),
                                      lifts: lifts,
                                      bodyweightRate: snapshot.trendRatePercentPerWeek,
                                      goalRate: settings.goalRatePercentPerWeek,
                                      nutritionDays: intake.map { NutritionDay(date: $0.date, kcal: $0.kcal, protein: $0.protein) },
                                      kcalTarget: snapshot.targetKcal,
                                      proteinTarget: snapshot.macros.protein,
                                      asOf: asOf)
    }

    /// The last twelve weeks (BlockReview): every lift's e1RM at both ends, trend bodyweight and waist.
    static func block(settings: UserSettings, programs: [Program], exercises: [Exercise], completed: [WorkoutSession],
                      weights: [BodyweightEntry], waist: [MeasurementEntry],
                      histories: [String: [SessionResult]]? = nil, asOf: Date = .now) -> BlockReview? {
        BlockReview.compute(sessionDates: completed.map(\.date),
                            weeklyTarget: settings.weeklyTarget(in: programs),
                            lifts: exercises.map { (name: $0.name, e1RM: e1RMPoints(histories?[$0.name] ?? $0.sessionResults())) },
                            weights: weights.map { DatedValue(date: $0.date, value: $0.kg) },
                            waist: waist.filter { $0.siteRaw == MeasurementSite.waist.rawValue }.map { DatedValue(date: $0.date, value: $0.cm) },
                            asOf: asOf)
    }

    /// Best e1RM per session, oldest first.
    static func e1RMPoints(_ history: [SessionResult]) -> [DatedValue] {
        history.compactMap { result in OneRepMax.best(from: result.sets).map { DatedValue(date: result.date, value: $0) } }
    }

    /// Every lift in `session`, against its own history.
    static func report(for session: WorkoutSession) -> SessionReport {
        SessionReport(lifts: session.orderedExercises.compactMap { exercise in
            SessionReport.lift(name: exercise.name, config: exercise.config, history: exercise.sessionResults(), sessionID: session.id)
        })
    }

    /// From the start of the workout to the last set ticked done; nil when no set was ticked.
    static func duration(of session: WorkoutSession) -> TimeInterval? {
        guard let end = session.sets.compactMap(\.completedAt).max(), end > session.date else { return nil }
        return end.timeIntervalSince(session.date)
    }
}
