import SwiftUI

/// Календарь активности: непрерывная вертикальная прокрутка месяцев с закреплённой строкой дней недели.
/// Только отображение — дни не выбираются и не реагируют на нажатия.
struct HistoryCalendarView: View {
    @Environment(TrackingStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel: HistoryCalendarViewModel?
    @State private var scrolledMonth: Int?
    @State private var isProgrammaticScroll = false

    var body: some View {
        VStack(spacing: 0) {
            if let viewModel {
                WeekdayHeader(calendar: viewModel.calendar)
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(viewModel.monthIndices, id: \.self) { index in
                            CalendarMonthView(month: viewModel.month(at: index), viewModel: viewModel)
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
                .scrollPosition(id: $scrolledMonth, anchor: .top)
                .modifier(ScrollPhaseTracker { isAnimating in
                    isProgrammaticScroll = isAnimating
                    // После программной прокрутки догружаем прошлые месяцы, если остановились у края.
                    if !isAnimating, let scrolledMonth {
                        viewModel.monthDidAppear(scrolledMonth)
                    }
                })
                // Позицию задаём после появления ScrollView, когда ленивый стек уже знает размеры.
                .onAppear { scrolledMonth = viewModel.currentMonthIndex }
                .accessibilityIdentifier("history.calendar")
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

    private struct ReloadKey: Equatable {
        let revision: Int
        let isRunning: Bool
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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: viewModel.title(for: month))
                .appTextStyle(.progress)
                // Текущий месяц выделяется акцентным цветом, как в системном календаре.
                .foregroundStyle(month.id == viewModel.currentMonthIndex ? AppColor.calendarAccent : AppColor.primaryText)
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
    }

    @ViewBuilder
    private func dayCell(_ day: Int?, column: Int) -> some View {
        if let day {
            let calendarDay = month.day(day)
            CalendarDayCell(
                day: day,
                isToday: calendarDay == viewModel.today,
                isWeekend: viewModel.calendar.isWeekend(column: column),
                hasActivity: viewModel.hasActivity(on: calendarDay),
                accessibilityDate: viewModel.calendar.date(of: calendarDay)
            )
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
