import Foundation
import Observation

@Observable
final class HistoryCalendarViewModel {
    /// Сколько месяцев в каждую сторону от текущего доступно сразу после открытия.
    static let initialRadius = 12
    /// Сколько месяцев добавляется при приближении к краю диапазона.
    static let pageSize = 12
    /// За сколько месяцев до края диапазона подгружается следующая порция.
    static let preloadThreshold = 3

    private(set) var monthRange: ClosedRange<Int>
    private(set) var activeDays: Set<CalendarDay> = []
    private(set) var today: CalendarDay
    private(set) var currentMonthIndex: Int

    @ObservationIgnored let calendar: ActivityCalendar
    @ObservationIgnored private let store: TrackingStore
    @ObservationIgnored private let now: () -> Date

    init(store: TrackingStore, calendar: ActivityCalendar = .russian(), now: @escaping () -> Date = Date.init) {
        self.store = store
        self.calendar = calendar
        self.now = now
        let date = now()
        let current = calendar.monthIndex(containing: date)
        currentMonthIndex = current
        today = calendar.day(containing: date)
        monthRange = (current - Self.initialRadius)...(current + Self.initialRadius)
    }

    nonisolated deinit {}

    var monthIndices: [Int] { Array(monthRange) }

    func month(at index: Int) -> CalendarMonth {
        calendar.month(at: index)
    }

    func title(for month: CalendarMonth) -> String {
        calendar.title(for: month, currentYear: today.year)
    }

    func hasActivity(on day: CalendarDay) -> Bool {
        activeDays.contains(day)
    }

    /// Перечитывает дни активности из хранилища сессий: завершённые сессии и текущую активную.
    /// Множество дней строится один раз, ячейки только проверяют вхождение.
    func reload() {
        let date = now()
        today = calendar.day(containing: date)
        currentMonthIndex = calendar.monthIndex(containing: date)
        do {
            var sessions = try store.completedSessions()
            if let active = try store.activeSession() {
                sessions.append(active)
            }
            activeDays = calendar.activeDays(for: sessions)
        } catch {
            // Календарь только отображает активность: при ошибке чтения оставляем прежние отметки,
            // а сообщение об ошибке показывает режим списка.
        }
    }

    /// Расширяет диапазон месяцев, когда на экране появляется месяц у его края.
    func monthDidAppear(_ index: Int) {
        if index - monthRange.lowerBound < Self.preloadThreshold {
            monthRange = (monthRange.lowerBound - Self.pageSize)...monthRange.upperBound
        }
        if monthRange.upperBound - index < Self.preloadThreshold {
            monthRange = monthRange.lowerBound...(monthRange.upperBound + Self.pageSize)
        }
    }
}
