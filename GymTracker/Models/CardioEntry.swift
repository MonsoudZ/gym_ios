import Foundation
import SwiftData

/// One cardio session (DESIGN.md §2.8). Logged on its own, not inside a lifting workout, so a
/// run on a rest day and a bike after legs are kept alike.
@Model
final class CardioEntry {
    var id: UUID = UUID()
    var date: Date = Date.now
    var kindRaw: String = CardioKind.run.rawValue
    var minutes: Double = 0
    /// Kilometres, whatever the display unit. Nil where distance means nothing (HIIT, stairs).
    var distanceKm: Double?
    var effortRaw: String = CardioEffort.moderate.rawValue
    var averageHeartRate: Double?
    var notes: String?
    /// The workout saved to Health for it, so deleting the entry can remove that too.
    var healthWorkoutID: UUID?

    init(date: Date = .now, kind: CardioKind, minutes: Double, distanceKm: Double? = nil,
         effort: CardioEffort, averageHeartRate: Double? = nil, notes: String? = nil) {
        self.date = date
        kindRaw = kind.rawValue
        self.minutes = minutes
        self.distanceKm = distanceKm
        effortRaw = effort.rawValue
        self.averageHeartRate = averageHeartRate
        self.notes = notes
    }

    var kind: CardioKind {
        get { CardioKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }

    var effort: CardioEffort {
        get { CardioEffort(rawValue: effortRaw) ?? .moderate }
        set { effortRaw = newValue.rawValue }
    }

    var session: CardioSession {
        CardioSession(date: date, kind: kind, minutes: minutes, distanceKm: distanceKm, effort: effort)
    }
}
