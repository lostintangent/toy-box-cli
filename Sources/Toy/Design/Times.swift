import Foundation

/// Times as `toy` writes them, in its calendar's time zone and locale, which tests pin to Cupertino's.
enum Times {
    /// A time of day, as a message's header shows it.
    static func time(_ date: Date, calendar: Calendar) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: calendar.locale ?? .current,
                                        calendar: calendar, timeZone: calendar.timeZone))
    }

    /// How long ago, as the Mac says an artifact's age, such as "5 min. ago", where anything newer than a minute is
    /// "now" rather than a count of seconds.
    static func age(_ date: Date, now: Date, locale: Locale) -> String {
        let formatter = ages[locale] ?? {
            let formatter = RelativeDateTimeFormatter()
            formatter.dateTimeStyle = .named
            formatter.unitsStyle = .short
            formatter.locale = locale
            ages[locale] = formatter
            return formatter
        }()
        return formatter.localizedString(for: now.timeIntervalSince(date) < 60 ? now : date, relativeTo: now)
    }

    /// One formatter for each locale, since making one is slow and every artifact's row asks.
    private static var ages: [Locale: RelativeDateTimeFormatter] = [:]
}
