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
    /// Сентябрь 2024 начинается в воскресенье и занимает шесть недель — самый высокий вид месяца.
    static let sixWeekSampleMonthIndex = ActivityCalendar.monthIndex(year: 2024, month: 9)

    private(set) var monthRange: ClosedRange<Int>
    private(set) var activeDays: Set<CalendarDay> = []
    /// Завершённые сессии в порядке списка истории — источник для шторки выбранного дня.
    private(set) var completedItems: [HistoryItem] = []
    private(set) var today: CalendarDay
    private(set) var currentMonthIndex: Int
    private(set) var loadError: (any Error)?

    @ObservationIgnored let calendar: ActivityCalendar
    @ObservationIgnored private let store: TrackingStore
    @ObservationIgnored private let now: () -> Date

    init(store: TrackingStore, calendar: ActivityCalendar = .current(), now: @escaping () -> Date = Date.init) {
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

    /// Месяц в фокусе показывается в полную контрастность, остальные приглушены.
    /// Пока позиция прокрутки неизвестна, в фокусе текущий календарный месяц.
    func isFocused(_ month: CalendarMonth, focusedMonth: Int?) -> Bool {
        month.id == (focusedMonth ?? currentMonthIndex)
    }

    /// Оранжевое название — только у текущего календарного месяца и только когда он в фокусе.
    func isTitleHighlighted(_ month: CalendarMonth, focusedMonth: Int?) -> Bool {
        month.id == currentMonthIndex && isFocused(month, focusedMonth: focusedMonth)
    }

    /// Завершённые сессии, начатые в выбранный день, в том же порядке, что и в списке истории.
    func sessions(on day: CalendarDay) -> [HistoryItem] {
        completedItems.filter { calendar.day(containing: $0.session.startDate) == day }
    }

    /// Заголовок шторки выбранного дня, например «30 ноября 2026» или «November 30, 2026».
    func sheetTitle(for day: CalendarDay) -> String {
        guard let date = calendar.date(of: day) else { return "" }
        return SessionDateFormatter.dayMonthYear(
            date,
            timeZone: calendar.calendar.timeZone,
            locale: calendar.calendar.locale ?? .current
        )
    }

    /// Перечитывает дни активности из хранилища сессий: завершённые сессии и текущую активную.
    /// Множество дней строится один раз, ячейки только проверяют вхождение.
    func reload() {
        refreshToday()
        do {
            var sessions = try store.completedSessions()
            completedItems = sessions.filter { !$0.isActive }.map(HistoryItem.init)
            if let active = try store.activeSession() {
                sessions.append(active)
            }
            activeDays = calendar.activeDays(for: sessions)
            loadError = nil
        } catch {
            // Прежние отметки остаются на экране, ошибку показывает тот же алерт, что и в списке.
            loadError = error
        }
    }

    /// Обновляет сегодняшний день, например после полуночи при возврате приложения в активное состояние.
    func refreshToday() {
        let date = now()
        today = calendar.day(containing: date)
        currentMonthIndex = calendar.monthIndex(containing: date)
    }

    /// Расширяет диапазон месяцев, когда на экране появляется месяц у его края.
    /// - Parameter extendsBackward: `false` во время программной прокрутки (например, системного
    ///   «наверх» по повторному тапу на таб): иначе каждая новая порция прошлых месяцев снова
    ///   отодвигает верх, прокрутка не заканчивается и приложение зависает.
    func monthDidAppear(_ index: Int, extendsBackward: Bool = true) {
        if extendsBackward, index - monthRange.lowerBound < Self.preloadThreshold {
            monthRange = (monthRange.lowerBound - Self.pageSize)...monthRange.upperBound
        }
        if monthRange.upperBound - index < Self.preloadThreshold {
            monthRange = monthRange.lowerBound...(monthRange.upperBound + Self.pageSize)
        }
    }
}
