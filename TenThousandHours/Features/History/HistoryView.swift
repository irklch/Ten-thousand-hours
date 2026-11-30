import SwiftUI

struct HistoryView: View {
    @Environment(TrackingStore.self) private var store
    @State private var viewModel: HistoryViewModel?
    @AppStorage(HistoryDisplayMode.storageKey) private var displayMode = HistoryDisplayMode.defaultMode
    @State private var isAddingSession = false

    var body: some View {
        NavigationStack {
            Group {
                switch displayMode {
                case .list:
                    if let viewModel {
                        content(viewModel)
                    } else {
                        AppColor.background
                    }
                case .calendar:
                    HistoryCalendarView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppColor.background)
            .modifier(HiddenNavigationTitle(title: "История"))
            // Без этого корневой экран получает большой заголовок, который дублирует надпись в тулбаре.
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .sheet(isPresented: $isAddingSession) {
                AddSessionView(viewModel: AddSessionViewModel(store: store))
            }
        }
        .task(id: store.sessionsRevision) {
            let model = viewModel ?? HistoryViewModel(store: store)
            model.reload()
            viewModel = model
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if #available(iOS 26.0, *) {
            // Без облака под заголовком: это текст, а не кнопка.
            ToolbarItem(placement: .topBarLeading) { title }
                .sharedBackgroundVisibility(.hidden)
            // Кнопки режимов в одной группе — общее облако.
            ToolbarItemGroup(placement: .topBarTrailing) { modeButtons }
            // Разделитель выносит «плюс» в отдельное облако.
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) { addButton }
        } else {
            ToolbarItem(placement: .topBarLeading) { title }
            ToolbarItemGroup(placement: .topBarTrailing) { modeButtons }
            ToolbarItem(placement: .topBarTrailing) { addButton }
        }
    }

    /// Заголовок у левого края отдельным элементом тулбара: системный inline-заголовок iOS 26
    /// ставится по центру между кнопками.
    private var title: some View {
        Text("История")
            .appTextStyle(.progress)
            .foregroundStyle(AppColor.primaryText)
            .fixedSize()
            .accessibilityAddTraits(.isHeader)
    }

    private var modeButtons: some View {
        ForEach(HistoryDisplayMode.allCases) { mode in
            HistoryDisplayModeButton(mode: mode, selection: $displayMode)
        }
    }

    /// Кнопка добавления доступна в обоих режимах: и в списке, и в календаре.
    private var addButton: some View {
        Button {
            isAddingSession = true
        } label: {
            Image(systemName: "plus")
        }
        .accessibilityLabel(Text("Добавить сессию"))
        .accessibilityIdentifier("history.add")
    }

    @ViewBuilder
    private func content(_ viewModel: HistoryViewModel) -> some View {
        @Bindable var viewModel = viewModel
        Group {
            if viewModel.isEmpty {
                ContentUnavailableView(
                    "Сессий пока нет",
                    systemImage: AppTab.history.systemImage,
                    description: Text("Завершённые сессии появятся здесь")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(viewModel.items) { item in
                            Button {
                                viewModel.edit(item)
                            } label: {
                                HistoryRow(
                                    duration: item.durationText,
                                    date: item.dateText,
                                    accessibilityLabel: item.accessibilityLabel
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint(Text("Изменить продолжительность"))
                            .accessibilityIdentifier("history.row")
                        }
                    }
                }
            }
        }
        .sheet(item: $viewModel.editedSession) { session in
            EditSessionDurationView(viewModel: viewModel.makeEditViewModel(for: session))
        }
        .alert(
            "Не удалось загрузить историю",
            isPresented: Binding(
                get: { viewModel.loadError != nil },
                set: { isPresented in
                    if !isPresented { viewModel.reload() }
                }
            )
        ) {
            Button("OK", role: .cancel) {}
        }
    }
}

/// Заголовок рисуется в тулбаре у левого края. Системный заголовок экрана задаётся (его
/// использует VoiceOver и переключатель приложений), но не отображается. До iOS 18 его нельзя
/// спрятать, поэтому там он не задаётся вовсе, чтобы не дублировать надпись.
private struct HiddenNavigationTitle: ViewModifier {
    let title: LocalizedStringKey

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content
                .navigationTitle(title)
                .toolbar(removing: .title)
        } else {
            content
        }
    }
}

#Preview {
    HistoryView()
        .environment(TrackingStore.preview())
}
