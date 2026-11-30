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
            .navigationTitle("История")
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
            // У сегментного переключателя своя подложка; общий фон Liquid Glass поверх неё
            // давал двойной контур, поэтому для переключателя он скрыт.
            ToolbarItem(placement: .topBarTrailing) {
                HistoryDisplayModePicker(mode: $displayMode)
            }
            .sharedBackgroundVisibility(.hidden)
            // Разделитель выносит «плюс» в отдельное облако.
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                addButton
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) {
                HistoryDisplayModePicker(mode: $displayMode)
            }
            ToolbarItem(placement: .topBarTrailing) {
                addButton
            }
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

#Preview {
    HistoryView()
        .environment(TrackingStore.preview())
}
