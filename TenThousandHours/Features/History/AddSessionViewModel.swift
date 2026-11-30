import Foundation
import Observation

@Observable
final class AddSessionViewModel {
    var date: Date
    var input = SessionDurationInput()
    private(set) var isSaving = false
    private(set) var saveError: (any Error)?

    @ObservationIgnored private let store: TrackingStore
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar

    init(store: TrackingStore, now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.store = store
        self.now = now
        self.calendar = calendar
        self.date = now()
    }

    nonisolated deinit {}

    /// Верхняя граница DatePicker: будущие даты выбрать нельзя.
    var latestSelectableDate: Date { now() }

    var validationMessage: String? {
        if case .failure(let error) = input.result {
            return error.message
        }
        return nil
    }

    var canSave: Bool {
        input.durationSeconds != nil && !isSaving && !isFutureDate
    }

    var saveErrorMessage: String? {
        saveError.map(SessionSaveErrorMessage.text(for:))
    }

    /// Время начала — начало выбранного дня в локальном часовом поясе.
    var startDate: Date {
        calendar.startOfDay(for: date)
    }

    func save() -> Bool {
        guard canSave, let seconds = input.durationSeconds else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            try store.addCompletedSession(startDate: startDate, durationSeconds: seconds)
            saveError = nil
            return true
        } catch {
            saveError = error
            return false
        }
    }

    func dismissSaveError() {
        saveError = nil
    }

    private var isFutureDate: Bool {
        startDate > calendar.startOfDay(for: now())
    }
}
