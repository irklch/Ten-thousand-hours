import XCTest
@testable import TenThousandHours

final class ManualSessionEntryTests: XCTestCase {
    private let day: TimeInterval = 86_400

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// Две сессии таймера: в первый день по 1 часу и спустя три дня, ещё 1 час.
    @MainActor
    private func makeStoreWithTimerSessions(
        storage: TestStorage,
        clock: TestClock
    ) -> TrackingStore {
        let store = TrackingStore(repository: storage.repository, now: clock.provider())
        store.restore()
        store.start()
        clock.advance(by: 3_600)
        store.stop()
        clock.advance(by: 3 * day)
        store.start()
        clock.advance(by: 3_600)
        store.stop()
        return store
    }

    @MainActor
    private func makeViewModel(store: TrackingStore, clock: TestClock) -> AddSessionViewModel {
        AddSessionViewModel(store: store, now: clock.provider(), calendar: calendar)
    }

    // MARK: - Создание и позиция в истории

    @MainActor
    func testManualEntryIsSavedAsCompletedSessionInChronologicalPosition() throws {
        let storage = try TestStorage.inMemory()
        let clock = TestClock()
        let firstDay = clock.now
        let store = makeStoreWithTimerSessions(storage: storage, clock: clock)
        let revision = store.sessionsRevision

        let viewModel = makeViewModel(store: store, clock: clock)
        XCTAssertEqual(calendar.startOfDay(for: viewModel.date), calendar.startOfDay(for: clock.now))
        XCTAssertEqual(viewModel.input, SessionDurationInput(hours: "", minutes: ""))
        viewModel.date = firstDay.addingTimeInterval(day)
        viewModel.input.hours = "2"
        viewModel.input.minutes = "30"
        XCTAssertTrue(viewModel.save())

        let history = HistoryViewModel(store: store)
        history.reload()
        XCTAssertEqual(history.items.map(\.durationText), ["1 ч", "2 ч 30 мин", "1 ч"])

        let manual = history.items[1].session
        let expectedStart = calendar.startOfDay(for: firstDay.addingTimeInterval(day))
        XCTAssertEqual(manual.startDate, expectedStart)
        XCTAssertEqual(manual.endDate, expectedStart.addingTimeInterval(9_000))
        XCTAssertEqual(manual.durationSeconds, 9_000)
        XCTAssertFalse(manual.isActive)
        XCTAssertGreaterThan(store.sessionsRevision, revision)
    }

    @MainActor
    func testManualEntryUpdatesProgress() throws {
        let storage = try TestStorage.inMemory()
        let clock = TestClock()
        let store = makeStoreWithTimerSessions(storage: storage, clock: clock)
        XCTAssertEqual(store.totalSeconds, 7_200)

        let viewModel = makeViewModel(store: store, clock: clock)
        viewModel.input.hours = "1243"
        XCTAssertTrue(viewModel.save())

        XCTAssertEqual(store.totalSeconds, 1_245 * 3_600)
        XCTAssertEqual(store.completedHours, 1_245)
        XCTAssertEqual(store.progress.filledDotCount, 1_245)
        XCTAssertEqual(ProgressFormatter.percent(store.progress), "12,45%")
    }

    @MainActor
    func testManualEntryKeepsActiveTimerRunning() throws {
        let storage = try TestStorage.inMemory()
        let clock = TestClock()
        let store = TrackingStore(repository: storage.repository, now: clock.provider())
        store.restore()
        store.start()
        let activeStart = try XCTUnwrap(try storage.repository.activeSession()?.startDate)
        clock.advance(by: 600)

        let viewModel = makeViewModel(store: store, clock: clock)
        viewModel.input.minutes = "45"
        XCTAssertTrue(viewModel.save())

        XCTAssertTrue(store.isRunning)
        XCTAssertEqual(try storage.repository.activeSession()?.startDate, activeStart)
        XCTAssertEqual(store.currentSessionElapsedSeconds, 600)
        XCTAssertEqual(store.totalSeconds, 2_700 + 600)
    }

    @MainActor
    func testManualEntryMarksDayInActivityCalendar() throws {
        let storage = try TestStorage.inMemory()
        let clock = TestClock()
        let store = TrackingStore(repository: storage.repository, now: clock.provider())
        store.restore()
        let calendarModel = HistoryCalendarViewModel(store: store, now: clock.provider())
        calendarModel.reload()
        let twoDaysAgo = clock.now.addingTimeInterval(-2 * day)
        let markedDay = calendarModel.calendar.day(containing: twoDaysAgo)
        XCTAssertFalse(calendarModel.hasActivity(on: markedDay))

        let viewModel = makeViewModel(store: store, clock: clock)
        viewModel.date = twoDaysAgo
        viewModel.input.minutes = "30"
        XCTAssertTrue(viewModel.save())

        // Календарь перечитывается по тому же `sessionsRevision`, что и список.
        calendarModel.reload()
        XCTAssertTrue(calendarModel.hasActivity(on: markedDay))
    }

    // MARK: - Валидация

    @MainActor
    func testZeroOrEmptyDurationCannotBeSaved() throws {
        let storage = try TestStorage.inMemory()
        let clock = TestClock()
        let store = TrackingStore(repository: storage.repository, now: clock.provider())
        store.restore()
        let viewModel = makeViewModel(store: store, clock: clock)

        for (hours, minutes) in [("", ""), ("0", ""), ("", "0"), ("0", "0")] {
            viewModel.input = SessionDurationInput(hours: hours, minutes: minutes)
            XCTAssertFalse(viewModel.canSave, "\(hours):\(minutes)")
            XCTAssertEqual(viewModel.validationMessage, SessionDurationInput.ValidationError.tooShort.message)
            XCTAssertFalse(viewModel.save())
        }
        viewModel.input = SessionDurationInput(hours: "", minutes: "60")
        XCTAssertFalse(viewModel.canSave)
        XCTAssertTrue(try storage.repository.completedSessions().isEmpty)
        XCTAssertThrowsError(try store.addCompletedSession(startDate: clock.now, durationSeconds: 0))
        XCTAssertTrue(try storage.repository.completedSessions().isEmpty)
    }

    @MainActor
    func testFutureDateCannotBeSaved() throws {
        let storage = try TestStorage.inMemory()
        let clock = TestClock()
        let store = TrackingStore(repository: storage.repository, now: clock.provider())
        store.restore()
        let viewModel = makeViewModel(store: store, clock: clock)
        viewModel.input.minutes = "10"

        viewModel.date = clock.now.addingTimeInterval(day)
        XCTAssertFalse(viewModel.canSave)
        XCTAssertFalse(viewModel.save())
        // Защита и в бизнес-логике: начало завтрашнего дня отклоняется независимо от формы.
        let tomorrow = calendar.startOfDay(for: clock.now.addingTimeInterval(day))
        XCTAssertThrowsError(try store.addCompletedSession(startDate: tomorrow, durationSeconds: 600)) {
            XCTAssertEqual($0 as? SessionError, .startDateInFuture)
        }
        XCTAssertNoThrow(try store.addCompletedSession(startDate: calendar.startOfDay(for: clock.now), durationSeconds: 600))
        XCTAssertEqual(try storage.repository.completedSessions().count, 1)
    }

    // MARK: - Поля ввода

    func testEmptyFieldsMeanZeroAndZeroComponentsAreShownEmpty() {
        XCTAssertEqual(SessionDurationInput(hours: "", minutes: "5").durationSeconds, 300)
        XCTAssertEqual(SessionDurationInput(hours: "2", minutes: "").durationSeconds, 7_200)
        XCTAssertEqual(SessionDurationInput(durationSeconds: 7_200), SessionDurationInput(hours: "2", minutes: ""))
        XCTAssertEqual(SessionDurationInput(durationSeconds: 1_800), SessionDurationInput(hours: "", minutes: "30"))
        XCTAssertEqual(SessionDurationInput(durationSeconds: 3_900), SessionDurationInput(hours: "1", minutes: "5"))
    }

    func testFieldInputDropsLeadingZerosAndRejectsInvalidCharacters() {
        XCTAssertEqual(SessionDurationInput.acceptedFieldText("01", previous: "0"), "1")
        XCTAssertEqual(SessionDurationInput.acceptedFieldText("007", previous: "00"), "7")
        XCTAssertEqual(SessionDurationInput.acceptedFieldText("00", previous: "0"), "0")
        XCTAssertEqual(SessionDurationInput.acceptedFieldText("10", previous: "1"), "10")
        XCTAssertEqual(SessionDurationInput.acceptedFieldText("1", previous: ""), "1")
        XCTAssertEqual(SessionDurationInput.acceptedFieldText("", previous: "0"), "")
        XCTAssertEqual(SessionDurationInput.acceptedFieldText("-5", previous: ""), "")
        XCTAssertEqual(SessionDurationInput.acceptedFieldText("-5", previous: "5"), "5")
        XCTAssertEqual(SessionDurationInput.acceptedFieldText("1a2", previous: "12"), "12")
        XCTAssertEqual(SessionDurationInput.acceptedFieldText("١٢", previous: "3"), "3")

        XCTAssertTrue(SessionDurationInput.isZero(""))
        XCTAssertTrue(SessionDurationInput.isZero("0"))
        XCTAssertTrue(SessionDurationInput.isZero("00"))
        XCTAssertFalse(SessionDurationInput.isZero("10"))
        XCTAssertFalse(SessionDurationInput.isZero("3"))
    }

    // MARK: - Редактирование и перезапуск

    @MainActor
    func testManualEntryCanBeEditedAndSurvivesRelaunch() throws {
        let url = try makeTemporaryStoreURL()
        let clock = TestClock()
        do {
            let storage = try TestStorage.onDisk(at: url)
            let store = TrackingStore(repository: storage.repository, now: clock.provider())
            store.restore()
            let add = makeViewModel(store: store, clock: clock)
            add.input.minutes = "40"
            XCTAssertTrue(add.save())

            let history = HistoryViewModel(store: store)
            history.reload()
            let edit = history.makeEditViewModel(for: history.items[0].session)
            XCTAssertEqual(edit.input, SessionDurationInput(hours: "", minutes: "40"))
            edit.input.hours = "1"
            XCTAssertTrue(edit.save())
        }

        let reopened = try TestStorage.onDisk(at: url)
        let store = TrackingStore(repository: reopened.repository, now: clock.provider())
        store.restore()
        let history = HistoryViewModel(store: store)
        history.reload()

        XCTAssertEqual(history.items.map(\.durationText), ["1 ч 40 мин"])
        XCTAssertEqual(history.items.first?.session.startDate, calendar.startOfDay(for: clock.now))
        XCTAssertEqual(store.totalSeconds, 6_000)
    }
}
