import SwiftUI

/// Календарь активности: постраничная вертикальная прокрутка месяцев с закреплённой строкой дней недели.
/// Месяц в фокусе стоит по центру, соседние частично видны сверху и снизу и приглушены.
/// Нажатие на дату открывает шторку с сессиями за этот день.
struct HistoryCalendarView: View {
    @Environment(TrackingStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel: HistoryCalendarViewModel?
    /// Месяц в фокусе: тот, что сейчас по центру. Не путать с текущим календарным месяцем.
    @State private var scrolledMonth: Int?
    @State private var isProgrammaticScroll = false
    @State private var selectedDay: CalendarDay?
    /// Высота страницы — высота месяца из шести недель, измеряется по образцу.
    @State private var pageHeight: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            if let viewModel {
                WeekdayHeader(calendar: viewModel.calendar)
                GeometryReader { proxy in
                    // Страницы строятся после измерения высоты, чтобы начальная позиция была точной.
                    if pageHeight > 0 {
                        // Всё, что остаётся от страницы, поровну делится на видимые края соседних месяцев.
                        monthPager(viewModel, neighborPeek: max((proxy.size.height - pageHeight) / 2, 0))
                    }
                }
                .background(alignment: .top) { pageHeightProbe(viewModel) }
            } else {
                AppColor.background
            }
        }
        .background(AppColor.background)
        // Как в Apple Calendar: компактный заголовок, под ним закреплённая строка дней недели.
        .navigationBarTitleDisplayMode(.inline)
        // Start не меняет `sessionsRevision`, поэтому активную сессию отслеживаем по `isRunning`.
        .task(id: ReloadKey(revision: store.sessionsRevision, isRunning: store.isRunning)) {
            let model = viewModel ?? HistoryCalendarViewModel(store: store)
            model.reload()
            viewModel = model
        }
        // Без таймеров: сегодняшний день пересчитывается при каждом возврате в приложение.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                viewModel?.refreshToday()
            }
        }
        // Шторка не трогает позицию прокрутки: после закрытия календарь остаётся на том же месяце.
        .sheet(item: $selectedDay) { day in
            if let viewModel {
                CalendarDaySessionsView(title: viewModel.sheetTitle(for: day), items: viewModel.sessions(on: day))
            }
        }
        // То же сообщение, что и в режиме списка; закрытие повторяет чтение.
        .alert(
            "Не удалось загрузить историю",
            isPresented: Binding(
                get: { viewModel?.loadError != nil },
                set: { isPresented in
                    if !isPresented { viewModel?.reload() }
                }
            )
        ) {
            Button("OK", role: .cancel) {}
        }
    }

    /// Невидимый образец самого высокого месяца (шесть недель) для измерения высоты страницы.
    /// Учитывает динамический размер шрифта.
    private func pageHeightProbe(_ viewModel: HistoryCalendarViewModel) -> some View {
        CalendarMonthView(
            month: viewModel.month(at: HistoryCalendarViewModel.sixWeekSampleMonthIndex),
            viewModel: viewModel,
            isFocused: true,
            isTitleHighlighted: false,
            onSelectDay: { _ in }
        )
        .fixedSize(horizontal: false, vertical: true)
        .hidden()
        .accessibilityHidden(true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageHeight = $0 }
    }

    private func monthPager(_ viewModel: HistoryCalendarViewModel, neighborPeek: CGFloat) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(viewModel.monthIndices, id: \.self) { index in
                    let month = viewModel.month(at: index)
                    CalendarMonthView(
                        month: month,
                        viewModel: viewModel,
                        isFocused: viewModel.isFocused(month, focusedMonth: scrolledMonth),
                        isTitleHighlighted: viewModel.isTitleHighlighted(month, focusedMonth: scrolledMonth),
                        onSelectDay: { selectedDay = $0 }
                    )
                    // Одна страница — один месяц. Все страницы одной высоты; месяц короче шести
                    // недель центрируется внутри своей.
                    .frame(maxWidth: .infinity, minHeight: pageHeight, maxHeight: pageHeight)
                    .onAppear {
                        viewModel.monthDidAppear(index, extendsBackward: !isProgrammaticScroll)
                    }
                }
            }
            .scrollTargetLayout()
            // У бесконечного календаря нет «верха»: системная прокрутка к началу
            // (тап по статус-бару, повторный тап на таб) для него отключена.
            .background(ScrollsToTopDisabler())
        }
        // Поля сверху и снизу оставляют видимыми края соседних месяцев.
        .contentMargins(.vertical, neighborPeek, for: .scrollContent)
        // Свайп перелистывает ровно на один месяц и фиксируется на нём.
        .scrollTargetBehavior(MonthPagingBehavior(pageHeight: pageHeight))
        .scrollIndicators(.hidden)
        // Привязка к верхнему краю: верх месяца встаёт под верхнее поле, снизу остаётся такое же
        // поле — месяц оказывается по центру. Центральная привязка не подходит: она учитывает
        // отступ под таб-баром и смещает месяц вниз.
        .scrollPosition(id: $scrolledMonth, anchor: .top)
        .modifier(ScrollPhaseTracker { isAnimating in
            isProgrammaticScroll = isAnimating
            // После программной прокрутки догружаем прошлые месяцы, если остановились у края.
            if !isAnimating, let scrolledMonth {
                viewModel.monthDidAppear(scrolledMonth)
            }
        })
        // При открытии в фокусе текущий календарный месяц. Позицию задаём после появления
        // ScrollView, когда ленивый стек уже знает размеры.
        .onAppear {
            if scrolledMonth == nil {
                scrolledMonth = viewModel.currentMonthIndex
            }
        }
        .accessibilityIdentifier("history.calendar")
    }

    private struct ReloadKey: Equatable {
        let revision: Int
        let isRunning: Bool
    }
}

/// Постраничная прокрутка: после жеста позиция фиксируется на границе страницы — не дальше
/// одного месяца от того, с которого жест начался. Страницы одинаковой высоты, поэтому позиция
/// месяца вычисляется без измерения разметки. Координаты цели отсчитываются от верхнего поля
/// прокрутки: позиция `k * pageHeight` ставит верх k-го месяца ровно под поле.
private struct MonthPagingBehavior: ScrollTargetBehavior {
    let pageHeight: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard pageHeight > 0 else { return }
        let start = page(at: context.originalTarget.rect.minY)
        var proposed = page(at: target.rect.minY)
        // Короткий быстрый свайп тоже листает: направление берём из скорости жеста.
        if proposed == start, abs(context.velocity.dy) > 0.3 {
            proposed += context.velocity.dy > 0 ? 1 : -1
        }
        let clamped = min(max(proposed, start - 1), start + 1)
        target.rect.origin.y = clamped * pageHeight
    }

    private func page(at offset: CGFloat) -> CGFloat {
        (offset / pageHeight).rounded()
    }
}

/// Шторка со списком завершённых сессий за выбранный день. Только просмотр.
private struct CalendarDaySessionsView: View {
    let title: String
    let items: [HistoryItem]

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView(
                        "Записей нет",
                        systemImage: AppTab.history.systemImage,
                        description: Text("За этот день сессий нет")
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(items) { item in
                                HistoryRow(
                                    duration: item.durationText,
                                    date: item.dateText,
                                    accessibilityLabel: item.accessibilityLabel,
                                    showsDisclosure: false
                                )
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppColor.background)
            .navigationTitle(Text(verbatim: title))
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("history.calendar.daySheet")
    }
}

/// Сообщает, идёт ли сейчас программная (не пользовательская) прокрутка. До iOS 18 фаза
/// прокрутки недоступна, и защиту обеспечивает только `ScrollsToTopDisabler`.
private struct ScrollPhaseTracker: ViewModifier {
    let onChange: (_ isAnimating: Bool) -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollPhaseChange { _, phase in
                onChange(phase == .animating)
            }
        } else {
            content
        }
    }
}

/// Находит `UIScrollView`, внутри которого лежит, и выключает у него `scrollsToTop`.
private struct ScrollsToTopDisabler: UIViewRepresentable {
    func makeUIView(context: Context) -> ProbeView {
        ProbeView()
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {}

    final class ProbeView: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            isUserInteractionEnabled = false
            var view = superview
            while let current = view {
                if let scrollView = current as? UIScrollView {
                    scrollView.scrollsToTop = false
                    return
                }
                view = current.superview
            }
        }
    }
}

private struct WeekdayHeader: View {
    let calendar: ActivityCalendar

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(calendar.weekdaySymbols.enumerated()), id: \.offset) { column, symbol in
                Text(verbatim: symbol)
                    .appTextStyle(.caption)
                    .foregroundStyle(calendar.isWeekend(column: column) ? AppColor.secondaryText : AppColor.primaryText)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, AppSpacing.small)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AppColor.separator)
                .frame(height: 0.5)
        }
        .accessibilityHidden(true)
    }
}

private struct CalendarMonthView: View {
    let month: CalendarMonth
    let viewModel: HistoryCalendarViewModel
    let isFocused: Bool
    let isTitleHighlighted: Bool
    let onSelectDay: (CalendarDay) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: viewModel.title(for: month))
                .appTextStyle(.progress)
                // Оранжевым выделяется только текущий календарный месяц, когда он в фокусе.
                .foregroundStyle(isTitleHighlighted ? AppColor.calendarAccent : AppColor.primaryText)
                .padding(.horizontal, AppSpacing.large)
                .padding(.top, AppSpacing.large)
                .padding(.bottom, AppSpacing.small)
                .accessibilityAddTraits(.isHeader)

            ForEach(Array(month.weeks.enumerated()), id: \.offset) { _, week in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        dayCell(week[column], column: column)
                            .frame(maxWidth: .infinity)
                    }
                }
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(AppColor.separator)
                        .frame(height: 0.5)
                }
            }
        }
        // Месяц вне фокуса целиком приглушён: названия, даты, точки и разделители становятся
        // еле заметными светло-серыми.
        .grayscale(isFocused ? 0 : 1)
        .opacity(isFocused ? 1 : 0.2)
        // Плавная смена контрастности при переходе фокуса на соседний месяц.
        .animation(.easeInOut(duration: 0.25), value: isFocused)
    }

    @ViewBuilder
    private func dayCell(_ day: Int?, column: Int) -> some View {
        if let day {
            let calendarDay = month.day(day)
            Button {
                onSelectDay(calendarDay)
            } label: {
                CalendarDayCell(
                    day: day,
                    isToday: calendarDay == viewModel.today,
                    isWeekend: viewModel.calendar.isWeekend(column: column),
                    hasActivity: viewModel.hasActivity(on: calendarDay),
                    accessibilityDate: viewModel.calendar.date(of: calendarDay)
                )
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Показать сессии за день"))
            .accessibilityIdentifier("history.calendar.day")
        } else {
            // Пустая ячейка той же высоты, что и ячейка с числом.
            CalendarDayCell(day: 0, isToday: false, isWeekend: false, hasActivity: false, accessibilityDate: nil)
                .hidden()
        }
    }
}

private struct CalendarDayCell: View {
    let day: Int
    let isToday: Bool
    let isWeekend: Bool
    let hasActivity: Bool
    let accessibilityDate: Date?

    @ScaledMetric(relativeTo: .body) private var circleDiameter: CGFloat = 34

    var body: some View {
        VStack(spacing: AppSpacing.xxSmall) {
            Text(verbatim: "\(day)")
                .fontWeight(isToday ? .semibold : .regular)
                .appTextStyle(.body)
                .foregroundStyle(numberColor)
                .frame(width: circleDiameter, height: circleDiameter)
                .background {
                    if isToday {
                        Circle().fill(AppColor.calendarAccent)
                    }
                }

            // Место под индикатор есть всегда, чтобы высота ячеек не менялась.
            Circle()
                .fill(AppColor.calendarActivityDot)
                .frame(width: 6, height: 6)
                .opacity(hasActivity ? 1 : 0)
                .accessibilityHidden(true)
        }
        .padding(.top, AppSpacing.small / 2)
        .padding(.bottom, AppSpacing.small)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityDate?.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "ru_RU"))) ?? ""))
        .accessibilityValue(hasActivity ? Text("Была активность") : Text(verbatim: ""))
    }

    private var numberColor: Color {
        if isToday { return AppColor.onPrimary }
        return isWeekend ? AppColor.secondaryText : AppColor.primaryText
    }
}

#Preview {
    HistoryCalendarView()
        .environment(TrackingStore.preview())
}
