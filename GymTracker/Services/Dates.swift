import Foundation

/// The app's date styles, so a day reads the same on every screen. The year is shown only when
/// it is not the current one, except where a date is a record kept for later (`withYear`).
nonisolated enum Dates {
    /// "Dec 14", or "Dec 14, 2025" in another year.
    static func day(_ date: Date, now: Date = .now, calendar: Calendar = .current, locale: Locale = .current) -> String {
        date.formatted(style(date, now: now, calendar: calendar, locale: locale).day().month(.abbreviated))
    }

    /// "Friday, Dec 14": a heading for one day, a session or a day being logged.
    static func weekday(_ date: Date, now: Date = .now, calendar: Calendar = .current, locale: Locale = .current) -> String {
        date.formatted(style(date, now: now, calendar: calendar, locale: locale).weekday(.wide).day().month(.abbreviated))
    }

    /// "Today", "Yesterday", else as `weekday`.
    static func relativeDay(_ date: Date, now: Date = .now, calendar: Calendar = .current, locale: Locale = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        return weekday(date, now: now, calendar: calendar, locale: locale)
    }

    /// "Dec 14, 2026", always with the year: a backup, an export, a goal reached.
    static func withYear(_ date: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        date.formatted(base(calendar: calendar, locale: locale).day().month(.abbreviated).year())
    }

    /// "Sep 28 – Dec 21, 2026", the year once at the end when both ends share it.
    static func range(_ from: Date, _ to: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let sameYear = calendar.component(.year, from: from) == calendar.component(.year, from: to)
        let start = sameYear
            ? from.formatted(base(calendar: calendar, locale: locale).day().month(.abbreviated))
            : withYear(from, calendar: calendar, locale: locale)
        return "\(start) – \(withYear(to, calendar: calendar, locale: locale))"
    }

    private static func base(calendar: Calendar, locale: Locale) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    }

    private static func style(_ date: Date, now: Date, calendar: Calendar, locale: Locale) -> Date.FormatStyle {
        let style = base(calendar: calendar, locale: locale)
        return calendar.component(.year, from: date) == calendar.component(.year, from: now) ? style : style.year()
    }
}
