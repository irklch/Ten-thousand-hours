import SwiftUI
import XCTest
@testable import TenThousandHours

final class HistoryCalendarTests: XCTestCase {
    private let calendar = ActivityCalendar.russian(timeZone: TimeZone(identifier: "Europe/Moscow")!)

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func month(_ year: Int, _ month: Int) -> CalendarMonth {
        calendar.month(at: ActivityCalendar.monthIndex(year: year, month: month))
    }

    // MARK: - Режим отображения

    @MainActor
    func testDisplayModeDefaultsToListAndPersists() throws {
        let suite = "HistoryCalendarTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let first = AppStorage(wrappedValue: HistoryDisplayMode.defaultMode, HistoryDisplayMode.storageKey, store: defaults)
        XCTAssertEqual(first.wrappedValue, .list)

        first.wrappedValue = .calendar
        let restored = AppStorage(wrappedValue: HistoryDisplayMode.defaultMode, HistoryDisplayMode.storageKey, store: defaults)
        XCTAssertEqual(restored.wrappedValue, .calendar)

        restored.wrappedValue = .list
        XCTAssertEqual(defaults.string(forKey: HistoryDisplayMode.storageKey), HistoryDisplayMode.list.rawValue)
    }

    // MARK: - Сетка месяца

    func testWeekStartsOnMondayAndWeekendIsLastTwoColumns() {
        XCTAssertEqual(calendar.weekdaySymbols.count, 7)
        XCTAssertEqual(calendar.weekdaySymbols.first?.uppercased(), "П")
        XCTAssertEqual(calendar.weekdaySymbols.last?.uppercased(), "В")
        XCTAssertEqual((0..<7).filter(calendar.isWeekend(column:)), [5, 6])
    }

    func testMonthLayoutIncludingLeapYears() {
        // 1 февраля 2024 — четверг, год високосный.
        let leapFebruary = month(2024, 2)
        XCTAssertEqual(leapFebruary.numberOfDays, 29)
        XCTAssertEqual(leapFebruary.leadingEmptyDays, 3)
        XCTAssertEqual(leapFebruary.weeks.count, 5)
        XCTAssertEqual(leapFebruary.weeks[0], [nil, nil, nil, 1, 2, 3, 4])

        XCTAssertEqual(month(2023, 2).numberOfDays, 28)
        XCTAssertEqual(month(1900, 2).numberOfDays, 28)
        XCTAssertEqual(month(2000, 2).numberOfDays, 29)

        // 1 сентября 2024 — воскресенье: шесть недель.
        let september = month(2024, 9)
        XCTAssertEqual(september.leadingEmptyDays, 6)
        XCTAssertEqual(september.weeks.count, 6)
        XCTAssertEqual(september.weeks.last, [30, nil, nil, nil, nil, nil, nil])

        // 1 февраля 2021 — понедельник, 28 дней: ровно четыре недели без пустых ячеек.
        let february2021 = month(2021, 2)
        XCTAssertEqual(february2021.leadingEmptyDays, 0)
        XCTAssertEqual(february2021.weeks.count, 4)
        XCTAssertEqual(february2021.weeks.flatMap { $0 }.compactMap { $0 }, Array(1...28))
    }

    func testMonthIndicesCrossYearBoundary() {
        let december = calendar.monthIndex(containing: date(2024, 12, 31))
        let january = calendar.month(at: december + 1)
        XCTAssertEqual(january.year, 2025)
        XCTAssertEqual(january.month, 1)
        XCTAssertEqual(calendar.month(at: december - 11).month, 1)
        XCTAssertEqual(calendar.month(at: december - 11).year, 2024)
        XCTAssertEqual(calendar.title(for: january, currentYear: 2025), "Январь")
        XCTAssertEqual(calendar.title(for: calendar.month(at: december), currentYear: 2025), "Декабрь 2024")
    }

    // MARK: - Индикаторы активности

    @MainActor
    func testActiveDaysFromStoreIncludeActiveSessionAndUseStartDay() throws {
        let storage = try TestStorage.inMemory()
        let clock = TestClock(date(2024, 3, 10, 23, 30))
        let store = TrackingStore(repository: storage.repository, now: clock.provider())
        store.restore()
        let viewModel = HistoryCalendarViewModel(store: store, calendar: calendar, now: clock.provider())

        // Сессия через полночь: отмечается только 10 марта, 11 марта остаётся без точки.
        store.start()
        clock.advance(by: 2 * 3_600)
        store.stop()
        // Две сессии 12 марта дают одну отметку.
        clock.now = date(2024, 3, 12, 9)
        store.start()
        clock.advance(by: 600)
        store.stop()
        clock.advance(by: 600)
        store.start()
        clock.advance(by: 600)
        store.stop()
        // Незавершённая сессия 14 марта тоже учитывается.
        clock.now = date(2024, 3, 14, 10)
        store.start()
        clock.advance(by: 30)

        viewModel.reload()

        XCTAssertEqual(viewModel.activeDays, [
            CalendarDay(year: 2024, month: 3, day: 10),
            CalendarDay(year: 2024, month: 3, day: 12),
            CalendarDay(year: 2024, month: 3, day: 14),
        ])
        XCTAssertFalse(viewModel.hasActivity(on: CalendarDay(year: 2024, month: 3, day: 11)))
        XCTAssertEqual(viewModel.today, CalendarDay(year: 2024, month: 3, day: 14))
    }

    @MainActor
    func testRefreshTodayAfterMidnight() throws {
        let storage = try TestStorage.inMemory()
        let clock = TestClock(date(2024, 12, 31, 23, 59))
        let store = TrackingStore(repository: storage.repository, now: clock.provider())
        let viewModel = HistoryCalendarViewModel(store: store, calendar: calendar, now: clock.provider())

        clock.advance(by: 120)
        viewModel.refreshToday()

        XCTAssertEqual(viewModel.today, CalendarDay(year: 2025, month: 1, day: 1))
        XCTAssertEqual(viewModel.currentMonthIndex, ActivityCalendar.monthIndex(year: 2025, month: 1))
    }

    // MARK: - Фокус месяца

    @MainActor
    func testFocusAndTitleHighlightSeparateCurrentAndFocusedMonth() throws {
        let storage = try TestStorage.inMemory()
        let clock = TestClock(date(2024, 3, 15))
        let store = TrackingStore(repository: storage.repository, now: clock.provider())
        let viewModel = HistoryCalendarViewModel(store: store, calendar: calendar, now: clock.provider())
        let march = month(2024, 3)
        let april = month(2024, 4)

        // До первой прокрутки в фокусе текущий календарный месяц, его название выделено.
        XCTAssertTrue(viewModel.isFocused(march, focusedMonth: nil))
        XCTAssertTrue(viewModel.isTitleHighlighted(march, focusedMonth: nil))
        XCTAssertFalse(viewModel.isFocused(april, focusedMonth: nil))

        // В фокусе другой месяц: он полноконтрастный, но не оранжевый, а текущий приглушён.
        XCTAssertTrue(viewModel.isFocused(april, focusedMonth: april.id))
        XCTAssertFalse(viewModel.isTitleHighlighted(april, focusedMonth: april.id))
        XCTAssertFalse(viewModel.isFocused(march, focusedMonth: april.id))
        XCTAssertFalse(viewModel.isTitleHighlighted(march, focusedMonth: april.id))
    }

    // MARK: - Сессии за день

    @MainActor
    func testSessionsOnDayIncludeTimerAndManualEntriesInListOrder() throws {
        let storage = try TestStorage.inMemory()
        let clock = TestClock(date(2024, 3, 12, 9))
        let store = TrackingStore(repository: storage.repository, now: clock.provider())
        store.restore()
        let viewModel = HistoryCalendarViewModel(store: store, calendar: calendar, now: clock.provider())

        // Сессия таймера 12 марта в 9:00.
        store.start()
        clock.advance(by: 600)
        store.stop()
        // Ручная запись тем же днём в 7:00 и запись в соседний день.
        _ = try store.addCompletedSession(startDate: date(2024, 3, 12, 7), durationSeconds: 1_200)
        _ = try store.addCompletedSession(startDate: date(2024, 3, 11, 23, 50), durationSeconds: 1_800)
        // Незавершённая сессия того же дня в шторку не попадает.
        clock.advance(by: 600)
        store.start()

        viewModel.reload()
        let day = CalendarDay(year: 2024, month: 3, day: 12)
        let items = viewModel.sessions(on: day)
        let listOrder = try store.completedSessions().filter { !$0.isActive }.map(\.id)

        XCTAssertEqual(items.map(\.durationSeconds).sorted(), [600, 1_200])
        XCTAssertEqual(items.map(\.id), listOrder.filter { id in items.contains { $0.id == id } })
        XCTAssertTrue(viewModel.sessions(on: CalendarDay(year: 2024, month: 3, day: 13)).isEmpty)
        XCTAssertEqual(viewModel.sessions(on: CalendarDay(year: 2024, month: 3, day: 11)).count, 1)
        XCTAssertEqual(viewModel.sheetTitle(for: day), "12 марта 2024")
    }

    // MARK: - Прокрутка

    @MainActor
    func testMonthRangeStartsAtCurrentMonthAndGrowsInBothDirections() throws {
        let storage = try TestStorage.inMemory()
        let clock = TestClock(date(2024, 1, 15))
        let store = TrackingStore(repository: storage.repository, now: clock.provider())
        let viewModel = HistoryCalendarViewModel(store: store, calendar: calendar, now: clock.provider())
        let current = ActivityCalendar.monthIndex(year: 2024, month: 1)
        let radius = HistoryCalendarViewModel.initialRadius
        let page = HistoryCalendarViewModel.pageSize

        XCTAssertEqual(viewModel.currentMonthIndex, current)
        XCTAssertEqual(viewModel.monthRange, (current - radius)...(current + radius))

        // Месяцы в середине диапазона не расширяют его.
        viewModel.monthDidAppear(current)
        XCTAssertEqual(viewModel.monthRange, (current - radius)...(current + radius))

        viewModel.monthDidAppear(viewModel.monthRange.lowerBound + 1)
        XCTAssertEqual(viewModel.monthRange.lowerBound, current - radius - page)
        XCTAssertEqual(viewModel.month(at: viewModel.monthRange.lowerBound).year, 2022)

        viewModel.monthDidAppear(viewModel.monthRange.upperBound)
        XCTAssertEqual(viewModel.monthRange.upperBound, current + radius + page)
        XCTAssertEqual(viewModel.month(at: viewModel.monthRange.upperBound).year, 2026)
    }

    @MainActor
    func testProgrammaticScrollDoesNotExtendRangeBackward() throws {
        let storage = try TestStorage.inMemory()
        let clock = TestClock(date(2024, 1, 15))
        let store = TrackingStore(repository: storage.repository, now: clock.provider())
        let viewModel = HistoryCalendarViewModel(store: store, calendar: calendar, now: clock.provider())
        let initialRange = viewModel.monthRange

        // Системная прокрутка к началу не должна бесконечно отодвигать верх календаря.
        viewModel.monthDidAppear(initialRange.lowerBound, extendsBackward: false)
        XCTAssertEqual(viewModel.monthRange, initialRange)

        // После её завершения пользователь снова может листать в прошлое.
        viewModel.monthDidAppear(initialRange.lowerBound)
        XCTAssertEqual(viewModel.monthRange.lowerBound, initialRange.lowerBound - HistoryCalendarViewModel.pageSize)
    }
}
