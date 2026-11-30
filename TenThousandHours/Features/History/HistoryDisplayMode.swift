import SwiftUI

/// Режим экрана «История». Последний выбранный режим хранится в `UserDefaults` приложения.
enum HistoryDisplayMode: String, CaseIterable, Identifiable {
    case list
    case calendar

    static let storageKey = "history.displayMode"
    static let defaultMode: HistoryDisplayMode = .list

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .list: "Список"
        case .calendar: "Календарь"
        }
    }

    var systemImage: String {
        switch self {
        case .list: "list.bullet"
        case .calendar: "calendar"
        }
    }
}

/// Кнопка одного режима в навигационной панели. Кнопки обоих режимов стоят в одной группе
/// тулбара, поэтому делят общее облако и совпадают по размеру с соседней кнопкой «плюс».
struct HistoryDisplayModeButton: View {
    let mode: HistoryDisplayMode
    @Binding var selection: HistoryDisplayMode

    private var isSelected: Bool { mode == selection }

    var body: some View {
        Button {
            selection = mode
        } label: {
            Label(mode.title, systemImage: mode.systemImage)
                .labelStyle(.iconOnly)
        }
        // Выбранный режим — основным цветом, второй — приглушённым. В тулбаре iOS 26
        // цвет иконки задаётся только через tint кнопки.
        .tint(isSelected ? AppColor.primaryText : AppColor.secondaryText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("history.displayMode.\(mode.rawValue)")
    }
}
