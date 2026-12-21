import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Settings → Data → Restore programs, goals and settings: reads a `setup.json` from Export to
/// CSV or a weekly backup, says what it will change, and writes it only when asked.
struct SetupRestoreView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var showingPicker = false
    @State private var fileName = ""
    @State private var snapshot: SetupSnapshot?
    @State private var plan: SetupRestorePlan?
    @State private var errorMessage: String?
    @State private var confirming = false
    @State private var restored = false

    var body: some View {
        Form {
            if restored {
                Section {
                    EmptyState("Restored", systemImage: "checkmark.circle",
                               description: "Programs, exercise settings, goals and Settings are back. Next, import workouts.csv, then the weigh-in, food and measurement files, from the same folder.") {
                        Button("Done") { dismiss() }
                    }
                }
            } else {
                Section {
                    Button(snapshot == nil ? "Choose setup.json" : "Choose a different file", systemImage: "doc.badge.plus") {
                        showingPicker = true
                    }
                } header: {
                    Text("File")
                } footer: {
                    Text("setup.json is written beside the CSV files by Export to CSV and by the weekly backup. Restore it first on a new phone, then import workouts.csv, so lifts you made yourself are matched by name.")
                }
                if let snapshot, let plan {
                    summary(snapshot, plan)
                    Section {
                        Button("Restore") { confirming = true }
                    } footer: {
                        Text("Your history is not touched. Exercises and programs not in the file are kept.")
                    }
                }
            }
        }
        .navigationTitle("Restore setup")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $showingPicker, allowedContentTypes: [.json, .data]) { result in
            switch result {
            case .success(let url): load(url)
            case .failure(let error): errorMessage = error.localizedDescription
            }
        }
        .confirmationDialog("Replace your settings with the file's?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Restore") {
                if let snapshot {
                    SetupBackup.restore(snapshot, context: context)
                    restored = true
                }
            }
        } message: {
            Text("Units, goal, profile, rep ranges and the programs the file names are set to what it holds.")
        }
        .alert("Could not read the file", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func summary(_ snapshot: SetupSnapshot, _ plan: SetupRestorePlan) -> some View {
        Section {
            LabeledContent("Saved", value: snapshot.exportedAt.formatted(date: .abbreviated, time: .shortened))
            LabeledContent("Exercises", value: "\(plan.exercisesUpdated) updated, \(plan.exercisesAdded.count) new")
            if plan.goals > 0 {
                LabeledContent("Lift goals", value: "\(plan.goals)")
            }
            LabeledContent("Programs", value: snapshot.programs.map(\.name).joined(separator: ", "))
            if let active = snapshot.activeProgram {
                LabeledContent("Active program", value: active)
            }
            LabeledContent("Units", value: snapshot.settings.usesMetric ? "kg" : "lb")
            LabeledContent("Goal", value: Goal(rawValue: snapshot.settings.goal)?.label ?? snapshot.settings.goal)
        } header: {
            Text(fileName)
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if !plan.programsReplaced.isEmpty {
                    Text("\(plan.programsReplaced.joined(separator: ", ")) \(plan.programsReplaced.count == 1 ? "is" : "are") already here; \(plan.programsReplaced.count == 1 ? "its" : "their") days are replaced by the file's.")
                }
                ForEach(plan.renamed, id: \.to) { rename in
                    Text("\(rename.from) is renamed \(rename.to), as on the phone the file came from.")
                }
                if !plan.missingExercises.isEmpty {
                    Text("Not in the file or on this phone, so left out of their days: \(plan.missingExercises.joined(separator: ", ")).")
                }
            }
        }
    }

    private func load(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            errorMessage = "The file could not be opened."
            return
        }
        do {
            let decoded = try SetupSnapshot.decode(data)
            fileName = url.lastPathComponent
            snapshot = decoded
            plan = SetupBackup.plan(decoded, context: context)
        } catch {
            snapshot = nil
            plan = nil
            errorMessage = error.localizedDescription
        }
    }
}
