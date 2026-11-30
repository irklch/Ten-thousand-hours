import Foundation

nonisolated struct SessionDurationInput: Equatable, Sendable {
    enum ValidationError: Error, Equatable, Sendable {
        case invalidHours
        case invalidMinutes
        case tooLarge
        case tooShort

        var message: String {
            switch self {
            case .invalidHours:
                String(localized: "Часы — целое неотрицательное число")
            case .invalidMinutes:
                String(localized: "Минуты — целое число от 0 до 59")
            case .tooLarge:
                String(localized: "Слишком большое значение")
            case .tooShort:
                String(localized: "Продолжительность должна быть не меньше 1 минуты")
            }
        }
    }

    /// Пустая строка означает `0`: в поле ноль показывается placeholder'ом, а не текстом.
    var hours: String
    var minutes: String

    init(hours: String, minutes: String) {
        self.hours = hours
        self.minutes = minutes
    }

    /// Пустая форма добавления: оба поля пустые (то есть `0`).
    init() {
        self.init(hours: "", minutes: "")
    }

    /// Нулевые компоненты остаются пустыми, чтобы не пришлось стирать `0` перед вводом.
    init(durationSeconds: Int) {
        let components = SessionDurationFormatter.components(durationSeconds)
        self.init(
            hours: Self.fieldText(for: components.hours),
            minutes: Self.fieldText(for: components.minutes)
        )
    }

    var result: Result<Int, ValidationError> {
        guard let hoursValue = Self.nonNegativeInteger(hours) else {
            return .failure(Self.isOnlyDigits(hours) ? .tooLarge : .invalidHours)
        }
        guard let minutesValue = Self.nonNegativeInteger(minutes), minutesValue <= 59 else {
            return .failure(.invalidMinutes)
        }
        let (hourSeconds, hoursOverflow) = hoursValue.multipliedReportingOverflow(by: 3_600)
        let (total, totalOverflow) = hourSeconds.addingReportingOverflow(minutesValue * 60)
        guard !hoursOverflow, !totalOverflow else {
            return .failure(.tooLarge)
        }
        guard total >= SessionRules.minimumDurationSeconds else {
            return .failure(.tooShort)
        }
        return .success(total)
    }

    var durationSeconds: Int? {
        if case .success(let seconds) = result {
            return seconds
        }
        return nil
    }

    /// Новое значение поля после ввода. Только ASCII-цифры принимаются, лишние ведущие нули убираются
    /// (`"01"` → `"1"`, `"00"` → `"0"`). Любой другой символ (`"-5"`, `"1a2"`) отклоняет изменение целиком:
    /// возвращается `previous`, значение не превращается в другое число.
    static func acceptedFieldText(_ text: String, previous: String) -> String {
        guard text.allSatisfy({ $0.isASCII && $0.isNumber }) else { return previous }
        let withoutLeadingZeros = text.drop { $0 == "0" }
        if withoutLeadingZeros.isEmpty {
            return text.isEmpty ? "" : "0"
        }
        return String(withoutLeadingZeros)
    }

    /// Поле, равное нулю (`""`, `"0"`, `"00"`), очищается при фокусе и после потери фокуса.
    static func isZero(_ text: String) -> Bool {
        text.allSatisfy { $0 == "0" }
    }

    private static func fieldText(for value: Int) -> String {
        value == 0 ? "" : String(value)
    }

    private static func nonNegativeInteger(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        // Пустое поле интерпретируется как 0.
        if trimmed.isEmpty { return 0 }
        guard isOnlyDigits(trimmed) else { return nil }
        return Int(trimmed)
    }

    private static func isOnlyDigits(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        return !trimmed.isEmpty && trimmed.allSatisfy { $0.isASCII && $0.isNumber }
    }
}
