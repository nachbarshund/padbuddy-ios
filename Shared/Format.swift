import Foundation

/// The app is German only, whatever the device is set to.
enum Format {
    static let locale = Locale(identifier: "de_DE")

    static func whole(_ value: Double) -> String {
        value.rounded().formatted(.number.precision(.fractionLength(0)).locale(locale))
    }

    static func speed(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)).locale(locale))
    }

    static func kilometers(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(2)).locale(locale))
    }

    /// 32:10, or 1:02:10 from an hour on.
    static func clock(_ seconds: Double) -> String {
        let all = Int(seconds)
        let (hours, minutes, rest) = (all / 3600, all / 60 % 60, all % 60)
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%02d:%02d", minutes, rest)
    }

    static func time(_ date: Date) -> String {
        date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(locale))
    }

    static func day(_ date: Date, calendar: Calendar = .current) -> String {
        relativeDay(date, calendar) ?? date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
    }

    /// For lists: the long names would not fit next to the steps.
    static func shortDay(_ date: Date, calendar: Calendar = .current) -> String {
        relativeDay(date, calendar) ?? date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(locale))
    }

    private static func relativeDay(_ date: Date, _ calendar: Calendar) -> String? {
        if calendar.isDateInToday(date) { return "Heute" }
        return calendar.isDateInYesterday(date) ? "Gestern" : nil
    }
}
