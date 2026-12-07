import Foundation

nonisolated enum SessionDurationFormatter {
    /// Краткая длительность: «2 ч 34 мин» / «2 hr, 34 min». Нулевые единицы не показываются.
    static func format(_ seconds: Int, locale: Locale = .current) -> String {
        let (hours, minutes) = components(seconds)
        return Duration.seconds(hours * 3_600 + minutes * 60).formatted(
            .units(allowed: [.hours, .minutes], width: .abbreviated, zeroValueUnits: .hide).locale(locale)
        )
    }

    static func spoken(_ seconds: Int, locale: Locale = .current) -> String {
        let (hours, minutes) = components(seconds)
        return Duration.seconds(hours * 3_600 + minutes * 60).formatted(
            .units(allowed: [.hours, .minutes], width: .wide, zeroValueUnits: .hide).locale(locale)
        )
    }

    static func components(_ seconds: Int) -> (hours: Int, minutes: Int) {
        let total = max(0, seconds)
        return (total / 3_600, total % 3_600 / 60)
    }
}

nonisolated enum SessionDateFormatter {
    /// Дата и время начала сессии: «9 ноября 2026 · 10:30» / «November 9, 2026 · 10:30 AM».
    /// Порядок частей даты и 12/24-часовой формат времени берутся из локали.
    static func format(
        _ date: Date,
        timeZone: TimeZone = .current,
        locale: Locale = .current
    ) -> String {
        let day = dayMonthYear(date, timeZone: timeZone, locale: locale)
        let time = date.formatted(
            Date.FormatStyle(locale: locale, calendar: gregorian(timeZone), timeZone: timeZone).hour().minute()
        )
        return "\(day) · \(time)"
    }

    /// Дата без времени: «9 ноября 2026» / «November 9, 2026».
    static func dayMonthYear(_ date: Date, timeZone: TimeZone = .current, locale: Locale = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = gregorian(timeZone)
        formatter.timeZone = timeZone
        formatter.dateFormat = dayMonthYearPattern(locale: locale)
        return formatter.string(from: date)
    }

    /// Шаблон «день, месяц словом, год» в порядке, принятом в локали. Для русского языка ICU
    /// добавляет «г.» после года — в макете его нет, поэтому суффикс убирается.
    static func dayMonthYearPattern(locale: Locale) -> String {
        let pattern = DateFormatter.dateFormat(fromTemplate: "dMMMMy", options: 0, locale: locale) ?? "d MMMM y"
        return pattern
            .replacingOccurrences(of: "'г'.", with: "")
            .trimmingCharacters(in: .whitespaces)
    }

    private static func gregorian(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}
