import Foundation
import ToyBoxKit

/// Times as `toy` writes them, in its calendar's time zone and locale, which tests pin to Cupertino's.
///
/// ToyBoxKit's `ChannelActivityTime` picks the day by its calendar but formats in the system's time zone, so its
/// label is written here from the day it picks, until it formats in its calendar's as `TranscriptDivider` does.
enum Times {
    /// A channel's last activity, as Mail and Messages show it: a time today, Yesterday, a weekday within the week,
    /// then a short date.
    static func activity(_ date: Date, now: Date, calendar: Calendar) -> String {
        let format = style(calendar)
        return switch ChannelActivityTime.day(of: date, now: now, calendar: calendar) {
        case .today: time(date, calendar: calendar)
        case .yesterday: String(localized: "Yesterday")
        case .weekday: date.formatted(format.weekday(.wide))
        case .older: date.formatted(format.month(.defaultDigits).day().year(.twoDigits))
        }
    }

    /// A time of day, as a message's header shows it.
    static func time(_ date: Date, calendar: Calendar) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: calendar.locale ?? .current,
                                        calendar: calendar, timeZone: calendar.timeZone))
    }

    private static func style(_ calendar: Calendar) -> Date.FormatStyle {
        Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
    }
}
