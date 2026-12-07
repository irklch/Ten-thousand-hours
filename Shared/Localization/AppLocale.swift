import Foundation

extension Locale {
    /// Локаль для форматирования дат, длительностей и чисел.
    ///
    /// `Locale.current` берёт язык из системы, даже если приложение показано на другом языке:
    /// при неподдерживаемом системном языке интерфейс уходит в английский fallback, а названия
    /// месяцев и единиц остались бы на системном языке. Здесь язык заменяется на язык интерфейса
    /// (`Bundle.main.preferredLocalizations`), а регион и пользовательские настройки — 12/24 ч,
    /// первый день недели, разделители чисел — сохраняются.
    nonisolated static var app: Locale {
        let current = Locale.current
        guard
            let localization = Bundle.main.preferredLocalizations.first,
            let languageCode = Locale.Language(identifier: localization).languageCode,
            languageCode != current.language.languageCode
        else { return current }

        var components = Locale.Components(locale: current)
        components.languageComponents.languageCode = languageCode
        components.languageComponents.script = nil
        return Locale(components: components)
    }
}
