import Foundation

/// Текст ошибки сохранения сессии для форм добавления и редактирования.
enum SessionSaveErrorMessage {
    static func text(for error: any Error) -> String {
        if let sessionError = error as? SessionError, let description = sessionError.errorDescription {
            return description
        }
        return String(localized: "Не удалось сохранить данные. Попробуйте ещё раз.")
    }
}
