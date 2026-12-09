import Foundation

/// Times as `toy` writes them, in its calendar's time zone and locale, which tests pin to Cupertino's.
enum Times {
    /// A time of day, as a message's header shows it.
    static func time(_ date: Date, calendar: Calendar) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: calendar.locale ?? .current,
                                        calendar: calendar, timeZone: calendar.timeZone))
    }
}
