import Foundation

/// Календарный день в часовом поясе `ActivityCalendar`.
nonisolated struct CalendarDay: Hashable, Identifiable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    var id: Self { self }
}

/// Сетка одного месяца: недели по 7 ячеек, `nil` — пустая ячейка до первого или после последнего дня.
nonisolated struct CalendarMonth: Identifiable, Equatable, Sendable {
    /// Порядковый номер месяца (`год * 12 + месяц - 1`): стабильный идентификатор для прокрутки.
    let id: Int
    let year: Int
    let month: Int
    let numberOfDays: Int
    let leadingEmptyDays: Int

    var weeks: [[Int?]] {
        var cells: [Int?] = Array(repeating: nil, count: leadingEmptyDays) + (1...numberOfDays).map(Optional.some)
        let remainder = cells.count % 7
        if remainder != 0 {
            cells += Array(repeating: nil, count: 7 - remainder)
        }
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    func day(_ day: Int) -> CalendarDay {
        CalendarDay(year: year, month: month, day: day)
    }
}

/// Расчёты дат для календаря активности. Все вычисления — через `Calendar` и `DateComponents`
/// в локальном часовом поясе. Названия месяцев и дней недели, а также первый день недели
/// берутся из региональных настроек пользователя.
nonisolated struct ActivityCalendar: Sendable {
    let calendar: Calendar

    /// Григорианский календарь с языком, регионом и первым днём недели из настроек устройства.
    static func current(timeZone: TimeZone = .current) -> ActivityCalendar {
        let system = Calendar.current
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale.current
        calendar.timeZone = timeZone
        calendar.firstWeekday = system.firstWeekday
        return ActivityCalendar(calendar: calendar)
    }

    /// Фиксированный русский календарь с неделей от понедельника — для детерминированных тестов.
    static func russian(timeZone: TimeZone = .current) -> ActivityCalendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "ru_RU")
        calendar.timeZone = timeZone
        calendar.firstWeekday = 2
        return ActivityCalendar(calendar: calendar)
    }

    func monthIndex(containing date: Date) -> Int {
        let components = calendar.dateComponents([.year, .month], from: date)
        return Self.monthIndex(year: components.year ?? 0, month: components.month ?? 1)
    }

    static func monthIndex(year: Int, month: Int) -> Int {
        year * 12 + month - 1
    }

    func day(containing date: Date) -> CalendarDay {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return CalendarDay(year: components.year ?? 0, month: components.month ?? 1, day: components.day ?? 1)
    }

    func month(at index: Int) -> CalendarMonth {
        // Целочисленное деление с округлением вниз: корректно и для отрицательных индексов.
        let year = Int((Double(index) / 12).rounded(.down))
        let month = index - year * 12 + 1
        let firstDay = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date()
        let numberOfDays = calendar.range(of: .day, in: .month, for: firstDay)?.count ?? 30
        let weekday = calendar.component(.weekday, from: firstDay)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        return CalendarMonth(id: index, year: year, month: month, numberOfDays: numberOfDays, leadingEmptyDays: leading)
    }

    /// Дни, в которые начиналась хотя бы одна сессия (включая активную). Сессия, перешедшая
    /// через полночь, отмечает только день начала.
    func activeDays(for sessions: [SessionSnapshot]) -> Set<CalendarDay> {
        Set(sessions.map { day(containing: $0.startDate) })
    }

    func date(of day: CalendarDay) -> Date? {
        calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day))
    }

    /// Однобуквенные названия дней недели, начиная с `firstWeekday`.
    var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        return (0..<7).map { symbols[(calendar.firstWeekday - 1 + $0) % 7] }
    }

    /// Суббота и воскресенье в столбце сетки `column` (0...6).
    func isWeekend(column: Int) -> Bool {
        let weekday = (calendar.firstWeekday - 1 + column) % 7 + 1
        return weekday == 1 || weekday == 7
    }

    /// Название месяца; год добавляется, если месяц не из текущего года.
    func title(for month: CalendarMonth, currentYear: Int) -> String {
        let name = calendar.standaloneMonthSymbols[month.month - 1].capitalized(with: calendar.locale)
        return month.year == currentYear ? name : "\(name) \(month.year)"
    }
}
