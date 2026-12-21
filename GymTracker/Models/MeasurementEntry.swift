import Foundation
import SwiftData

/// One tape measurement on one day. A day holds at most one per site: saving again replaces it.
@Model
final class MeasurementEntry {
    var date: Date   // start of day
    var siteRaw: String
    var cm: Double

    var site: MeasurementSite? { MeasurementSite(rawValue: siteRaw) }

    init(date: Date, site: MeasurementSite, cm: Double) {
        self.date = Calendar.current.startOfDay(for: date)
        self.siteRaw = site.rawValue
        self.cm = cm
    }
}
