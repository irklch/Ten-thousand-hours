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

/// Компактный переключатель режимов в правой части навигационной панели.
struct HistoryDisplayModePicker: View {
    @Binding var mode: HistoryDisplayMode

    var body: some View {
        Picker(selection: $mode) {
            ForEach(HistoryDisplayMode.allCases) { mode in
                Label(mode.title, systemImage: mode.systemImage)
                    .labelStyle(.iconOnly)
                    .tag(mode)
            }
        } label: {
            Text("Режим отображения")
        }
        .pickerStyle(.segmented)
        .fixedSize()
        .accessibilityIdentifier("history.displayMode")
    }
}
