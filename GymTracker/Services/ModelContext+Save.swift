import Foundation
import SwiftData
import os

nonisolated extension ModelContext {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "GymTracker", category: "persistence")

    /// Saves, and logs instead of throwing when the save fails. Use where a failed save
    /// has no user-facing recovery; the caller's name is included so the log says where.
    func saveOrLog(caller: String = #function) {
        do {
            try save()
        } catch {
            Self.logger.error("Save failed in \(caller, privacy: .public): \(error, privacy: .public)")
        }
    }
}

/// Reads for the app's own code, which runs on the main actor with the models.
extension ModelContext {
    /// Every stored `T`, or none when the fetch fails (logged): for reads whose caller carries on
    /// with what there is rather than stopping.
    func all<T: PersistentModel>(_ type: T.Type, sortBy: [SortDescriptor<T>] = [], caller: String = #function) -> [T] {
        do {
            return try fetch(FetchDescriptor<T>(sortBy: sortBy))
        } catch {
            Self.logger.error("Fetch of \(String(describing: T.self), privacy: .public) failed in \(caller, privacy: .public): \(error, privacy: .public)")
            return []
        }
    }

    /// The one settings record, once onboarding or seeding has made it.
    var settings: UserSettings? { all(UserSettings.self).first }
}
