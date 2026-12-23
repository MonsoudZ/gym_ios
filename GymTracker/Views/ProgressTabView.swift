import SwiftUI
import SwiftData
import Charts

struct ProgressTabView: View {
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var settingsList: [UserSettings]
    @Query(sort: \Program.createdAt) private var programs: [Program]
    @Query(sort: \BodyweightEntry.date) private var weights: [BodyweightEntry]
    /// The nutrition snapshot's window, as on the Today tab, so the targets the review checks
    /// protein against are the ones shown there.
    @Query private var intake: [IntakeEntry]
    @Query(sort: \MeasurementEntry.date) private var measurements: [MeasurementEntry]
    @Environment(\.switchTab) private var switchTab
    @State private var cardioSheet: CardioSheet?

    init() {
        let cutoff = Calendar.current.date(byAdding: .day, value: -NutritionService.intakeLookbackDays, to: .now) ?? .distantPast
        _intake = Query(filter: #Predicate<IntakeEntry> { $0.date >= cutoff })
    }

    private var completed: [WorkoutSession] { sessions.filter(\.isCompleted) }
    private var metric: Bool { settingsList.first?.usesMetric ?? false }
    /// `sessions` is sorted newest first, so this is the most recent completed one.
    private var lastSession: WorkoutSession? { sessions.first(where: \.isCompleted) }

    var body: some View {
        NavigationStack {
            List {
                if let lastSession {
                    if let settings = settingsList.first {
                        let histories = ReviewService.histories(exercises)
                        let review = ReviewService.review(settings: settings, programs: programs, exercises: exercises,
                                                          completed: completed, weights: weights, intake: intake,
                                                          histories: histories)
                        Section {
                            NavigationLink { TrainingReviewView(review: review, metric: metric) } label: {
                                ReviewSummary(review: review)
                            }
                            .accessibilityIdentifier("weeklyReviewLink")
                        } header: {
                            Text("This week")
                        }
                        if let block = ReviewService.block(settings: settings, programs: programs, exercises: exercises,
                                                           completed: completed, weights: weights, waist: measurements,
                                                           histories: histories) {
                            Section {
                                NavigationLink { BlockReviewView(block: block, metric: metric) } label: {
                                    BlockSummary(block: block, metric: metric)
                                }
                                .accessibilityIdentifier("blockReviewLink")
                            } header: {
                                Text("Last 12 weeks")
                            }
                        }
                    }
                    Section {
                        NavigationLink { SessionEditorView(session: lastSession) } label: {
                            LastSessionSummary(session: lastSession, metric: metric)
                        }
                    } header: {
                        Text("Last session")
                    } footer: {
                        Text("Tap to correct a set or delete the workout.")
                    }
                    CardioSection(metric: metric, sheet: $cardioSheet)
                    Section {
                        VolumeChart(volume: PlanService.averageWeeklyVolume(completedSessions: completed))
                        NavigationLink("Week by week, per muscle") { MuscleVolumeHistoryView() }
                    } header: {
                        Text("Hard sets per muscle per week")
                    } footer: {
                        Text("Two-week average, as the Today tab reads it. Dashed lines: 10 sets minimum, 20 where returns flatten.")
                    }
                    Section("Lifts") {
                        let trained = exercises.filter { $0.sets.contains { $0.session?.isCompleted == true } }
                        ForEach(trained, id: \.persistentModelID) { exercise in
                            NavigationLink(value: exercise) { LiftRow(exercise: exercise, metric: metric) }
                        }
                    }
                } else {
                    EmptyState("No workouts yet", systemImage: "figure.strengthtraining.traditional",
                               description: "Finish a workout and it will show here, with your lifts and weekly volume.") {
                        Button("Start workout") { switchTab(.today) }
                    }
                    CardioSection(metric: metric, sheet: $cardioSheet)
                }
            }
            .navigationTitle("Progress")
            .navigationDestination(for: Exercise.self) { ExerciseProgressView(exercise: $0) }
            .sheet(item: $cardioSheet) { CardioLogSheet(entry: $0.entry) }
        }
    }
}
