import SwiftUI
import SwiftData

/// What a program adds up to, live (DESIGN.md §2.6): sessions and their length, weekly hard sets
/// per muscle against the 10–20 band, what to know, and a set or two that would bring a short
/// muscle up, each applied with one tap. Recomputed from the program on every change.
struct ProgramAnalysisSection: View {
    var program: Program
    var exercises: [Exercise]
    var settings: UserSettings?
    @Environment(\.modelContext) private var context

    var body: some View {
        let sessionsPerWeek = settings?.analysisSessionsPerWeek
        let planned = program.planned(from: exercises)
        let result = ProgramAnalysis.analyze(planned, sessionsPerWeek: sessionsPerWeek)
        let suggestions = ProgramAnalysis.suggestions(planned, sessionsPerWeek: sessionsPerWeek)
        Section {
            Text(ProgramAnalysis.headline(result))
                .font(.subheadline.weight(.medium))
            VolumeChart(volume: result.weeklySets, emptyText: "Add exercises to a day to see the weekly sets per muscle.")
            ForEach(suggestions, id: \.liftID) { suggestion in
                suggestionRow(suggestion)
            }
        } header: {
            Text("Hard sets per muscle per week")
        } footer: {
            Text(footer(result, sessionsPerWeek: sessionsPerWeek, hasSuggestions: !suggestions.isEmpty))
        }
    }

    private func suggestionRow(_ suggestion: ProgramAnalysis.Suggestion) -> some View {
        let exercise = exercises.first { $0.id == suggestion.liftID }
        let changes = suggestion.changes.map {
            "\($0.muscle.displayName.lowercased()) \(ProgramAnalysis.setsText($0.from)) → \(ProgramAnalysis.setsText($0.to))"
        }
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(exercise?.name ?? "Exercise"): \(suggestion.fromSets) → \(suggestion.toSets) sets")
                    .font(.subheadline)
                Text(changes.joined(separator: ", ")).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Apply") {
                guard let exercise else { return }
                // On this program's days only: the exercise keeps its own count elsewhere.
                let extra = suggestion.toSets - suggestion.fromSets
                for day in program.days where day.exerciseIDs.contains(exercise.id) {
                    day.setSetCount(min(ProgramAnalysis.maxSuggestedSets, day.setCount(for: exercise) + extra), for: exercise)
                }
                context.saveOrLog()
            }
            .buttonStyle(.bordered)
            .disabled(exercise == nil)
            .accessibilityLabel("Apply: \(exercise?.name ?? "exercise") to \(suggestion.toSets) sets")
        }
    }

    private func footer(_ result: ProgramAnalysis.Result, sessionsPerWeek: Int?, hasSuggestions: Bool) -> String {
        var lines = ProgramAnalysis.notes(result)
        if hasSuggestions {
            lines.append("Apply changes the sets in this program only.")
        }
        if let sessionsPerWeek, sessionsPerWeek != program.days.count {
            lines.append("Counted at your \(Units.count(sessionsPerWeek, "workout")) a week (Settings → Training), so the \(Units.count(program.days.count, "day")) take \(sessionsPerWeek < program.days.count ? "more" : "less") than a week to go round.")
        } else {
            lines.append("One run through the days is a week. A muscle counts a full set as a main mover and half as a helper; dashed lines at 10 and 20.")
        }
        return lines.joined(separator: "\n\n")
    }
}

/// The written description of a built-in, while the program still matches it; once days or
/// exercises change, it says so, since the live numbers are then the ones that describe it.
struct ProgramDescription: View {
    var program: Program
    var exercises: [Exercise]

    var body: some View {
        if !program.summary.isEmpty {
            if program.matchesBuiltIn(exercises: exercises) {
                Text(program.summary)
            } else {
                Text("Changed from the original. As first written: \(program.summary)")
            }
        }
    }
}
