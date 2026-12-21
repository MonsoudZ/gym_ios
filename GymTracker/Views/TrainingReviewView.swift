import SwiftUI
import SwiftData
import Charts

/// The Progress tab's top card: the review's one sentence, the last eight weeks of workouts and
/// the streak. Tapping it opens the full review.
struct ReviewSummary: View {
    var review: TrainingReview

    private var isConcern: Bool { review.notes.first?.isConcern == true }

    private var stats: String {
        var parts: [String] = []
        let current = review.currentWeek?.sessions ?? 0
        parts.append(review.weeklyTarget > 0 ? "This week \(current) of \(review.weeklyTarget)" : "This week \(current)")
        if review.streakWeeks > 0 { parts.append("\(review.streakWeeks)-week streak") }
        let climbing = review.count(.climbing)
        if climbing > 0 { parts.append("\(climbing) climbing") }
        let stalled = review.count(.stalled)
        if stalled > 0 { parts.append("\(stalled) stalled") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(review.headline).font(.subheadline.weight(.medium))
            } icon: {
                Image(systemName: isConcern ? "exclamationmark.circle" : "checkmark.circle.fill")
                    .foregroundStyle(isConcern ? Color.orange : Color.green)
            }
            WeeksChart(review: review)
                .frame(height: 70)
            Text(stats)
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

/// Workouts per calendar week against the weekly target. This week is drawn lighter: it is not over.
struct WeeksChart: View {
    var review: TrainingReview

    private func color(_ week: WeekCount) -> Color {
        if week.isCurrent { return Color.accentColor.opacity(0.45) }
        if review.weeklyTarget > 0, week.sessions >= review.weeklyTarget { return Color.green }
        return Color.accentColor
    }

    var body: some View {
        Chart {
            ForEach(review.weeks, id: \.start) { week in
                BarMark(x: .value("Week", week.start, unit: .weekOfYear), y: .value("Workouts", week.sessions))
                    .foregroundStyle(color(week))
            }
            if review.weeklyTarget > 0 {
                RuleMark(y: .value("Target", review.weeklyTarget))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
        }
        .chartYScale(domain: 0...max(review.weeklyTarget, review.weeks.map(\.sessions).max() ?? 0, 1))
        .accessibilityLabel("Workouts per week, last \(review.weeks.count) weeks")
        .accessibilityValue(review.weeks.map { "\($0.sessions)" }.joined(separator: ", "))
    }
}

/// The week in full (DESIGN.md §4, "Weekly review"): every note, workouts against the target,
/// each recent lift's direction, goals, and bodyweight and food against the nutrition targets.
struct TrainingReviewView: View {
    var review: TrainingReview
    var metric: Bool
    @Query(sort: \Exercise.name) private var exercises: [Exercise]

    var body: some View {
        let byName = Dictionary(exercises.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        let withGoals = exercises.filter { $0.goal != nil }
        List {
            Section {
                ForEach(review.notes, id: \.self) { note in
                    Label {
                        Text(note.text).font(.subheadline)
                    } icon: {
                        Image(systemName: icon(note.kind))
                            .foregroundStyle(note.isConcern ? Color.orange : Color.green)
                    }
                }
            }

            Section {
                WeeksChart(review: review)
                    .frame(height: 140)
                row("This week", value: review.weeklyTarget > 0
                    ? "\(review.currentWeek?.sessions ?? 0) of \(review.weeklyTarget)"
                    : "\(review.currentWeek?.sessions ?? 0)")
                if let last = review.lastFullWeek {
                    row("Last week", value: review.weeklyTarget > 0 ? "\(last.sessions) of \(review.weeklyTarget)" : "\(last.sessions)")
                }
                row("Weeks in a row on target", value: "\(review.streakWeeks)")
                if let days = review.daysSinceLastSession {
                    row("Last workout", value: days == 0 ? "Today" : days == 1 ? "Yesterday" : "\(days) days ago")
                }
            } header: {
                Text("Workouts")
            } footer: {
                Text(review.weeklyTarget > 0
                     ? "The target is \(review.weeklyTarget) a week. Change it in Settings → Weekly target."
                     : "Set a weekly target in Settings to track a streak.")
            }

            if !review.lifts.isEmpty {
                Section {
                    ForEach(review.lifts, id: \.name) { lift in
                        if let exercise = byName[lift.name] {
                            NavigationLink(value: exercise) { liftRow(lift) }
                        } else {
                            liftRow(lift)
                        }
                    }
                } header: {
                    Text("Lifts, last 4 weeks")
                } footer: {
                    Text("Climbing: estimated 1RM up \(Units.number(TrainingReview.climbingPercent))% or more over four weeks, or since the first session for a newer lift. Stalled is the engine's own call, the one the Today tab acts on.")
                }
            }

            if !withGoals.isEmpty {
                Section("Goals") {
                    ForEach(withGoals, id: \.persistentModelID) { exercise in
                        NavigationLink(value: exercise) { GoalRow(exercise: exercise, metric: metric) }
                    }
                }
            }

            Section {
                if let rate = review.bodyweightRate {
                    row("Bodyweight trend", value: "\(signed(rate))%/week", detail: "goal \(signed(review.goalRate))%")
                } else {
                    row("Bodyweight trend", value: "No recent weigh-ins", detail: nil)
                }
                if let food = review.nutrition {
                    row("Calories", value: "\(Units.number(food.averageKcal, maxFraction: 0)) kcal/day",
                        detail: "target \(Units.number(food.kcalTarget, maxFraction: 0))")
                    row("Protein", value: "\(Units.number(food.averageProtein, maxFraction: 0)) g/day",
                        detail: "target \(Units.number(food.proteinTarget, maxFraction: 0))")
                    row("Protein target hit", value: "\(food.proteinDaysHit) of \(food.loggedDays) logged days")
                } else {
                    row("Food", value: "Nothing logged in the last 7 days")
                }
            } header: {
                Text("Body and food, last 7 days")
            } footer: {
                Text("Averages over the days with food logged, today left out. Protein counts as hit at \(Units.number(TrainingReview.proteinShortfall * 100, maxFraction: 0))% of target.")
            }
        }
        .navigationTitle("Weekly review")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func liftRow(_ lift: LiftStatus) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(lift.name)
                if let change = lift.change, let percent = lift.changePercent {
                    Text("\(change >= 0 ? "+" : "−")\(Units.weight(abs(change), metric: metric)) (\(signed(percent))%)")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Label(lift.trend.label, systemImage: lift.trend.systemImage)
                .font(.caption.weight(.medium))
                .foregroundStyle(color(lift.trend))
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ label: String, value: String, detail: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(value).monospacedDigit()
                if let detail { Text(detail).font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func color(_ trend: LiftTrend) -> Color {
        switch trend {
        case .climbing: .green
        case .stalled: .orange
        case .holding, .new: .secondary
        }
    }

    private func icon(_ kind: ReviewNote.Kind) -> String {
        switch kind {
        case .inactive, .consistency: "calendar.badge.exclamationmark"
        case .protein: "fork.knife"
        case .bodyweight: "scalemass"
        case .stalled: "exclamationmark.triangle"
        case .onTrack: "checkmark.circle.fill"
        }
    }

    private func signed(_ value: Double) -> String {
        "\(value >= 0 ? "+" : "−")\(Units.number(abs(value), maxFraction: 2))"
    }
}

/// A lift's goal in a list: the target, progress toward it, and roughly when.
struct GoalRow: View {
    var exercise: Exercise
    var metric: Bool

    var body: some View {
        if let goal = exercise.goal {
            let status = GoalProjection.status(goal: goal, history: exercise.sessionResults(), asOf: .now)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(exercise.name)
                    Spacer()
                    Text("\(Units.weight(goal.weightKg, metric: metric)) × \(goal.reps)").monospacedDigit().foregroundStyle(.secondary)
                }
                if let progress = status.progress, !isMet(status) {
                    ProgressView(value: progress).tint(.green)
                }
                Text(shortText(status)).font(.caption).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func isMet(_ status: GoalStatus) -> Bool {
        if case .met = status.outcome { return true }
        return false
    }

    private func shortText(_ status: GoalStatus) -> String {
        switch status.outcome {
        case .met: "Reached"
        case .onTrack(let weeks, _) where weeks <= 0: "Estimated 1RM is there; the next heavy session is the test"
        case .onTrack(let weeks, _): weeks < 1.5 ? "Within a couple of weeks at the current rate" : "About \(Int(weeks.rounded())) weeks at the current rate"
        case .notClimbing: "Not climbing over the last 12 weeks"
        case .needsHistory: "Needs three sessions over three weeks to project"
        case .noProjection: "Reached when a set gets there"
        }
    }
}
