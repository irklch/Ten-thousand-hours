import Foundation

nonisolated enum ProgressGoal {
    static let targetHours = 10_000
    static let secondsPerHour = 3_600
    static let targetSeconds = targetHours * secondsPerHour
}

nonisolated struct ProgressSnapshot: Equatable, Sendable {
    let totalSeconds: Int
    let completedHours: Int
    let progressPercent: Double
    let filledDotCount: Int
    let goalReached: Bool
}

nonisolated enum ProgressCalculator {
    static func progress(completedSessionsSeconds: Int, activeSessionSeconds: Int) -> ProgressSnapshot {
        let totalSeconds = saturatingSum(max(0, completedSessionsSeconds), max(0, activeSessionSeconds))
        let completedHours = totalSeconds / ProgressGoal.secondsPerHour
        let percent = Double(totalSeconds) / Double(ProgressGoal.targetSeconds) * 100

        return ProgressSnapshot(
            totalSeconds: totalSeconds,
            completedHours: completedHours,
            progressPercent: min(percent, 100),
            filledDotCount: min(completedHours, ProgressGoal.targetHours),
            goalReached: totalSeconds >= ProgressGoal.targetSeconds
        )
    }

    /// Сумма длительностей без переполнения `Int`: отредактированные сессии могут быть очень длинными,
    /// а сумма выше `Int.max` всё равно означает выполненную цель.
    static func saturatingSum(_ lhs: Int, _ rhs: Int) -> Int {
        let (sum, overflow) = lhs.addingReportingOverflow(rhs)
        return overflow ? (rhs > 0 ? .max : .min) : sum
    }

    /// Цель завершена, когда завершённые сессии в сумме дают не меньше 10 000 часов.
    /// Идущая сессия не учитывается: её время ещё может быть отброшено или изменено.
    static func isGoalCompleted(completedSessionsSeconds: Int) -> Bool {
        progress(completedSessionsSeconds: completedSessionsSeconds, activeSessionSeconds: 0).goalReached
    }
}

nonisolated enum ProgressFormatter {
    /// Процент с двумя знаками после запятой: «12,45%» / «12.45%». Разделители — по локали,
    /// знак процента без пробела, как в макете.
    static func percent(_ progress: ProgressSnapshot, locale: Locale = .current) -> String {
        let cappedSeconds = min(progress.totalSeconds, ProgressGoal.targetSeconds)
        let hundredthsOfPercent = cappedSeconds * 10_000 / ProgressGoal.targetSeconds
        let value = Double(hundredthsOfPercent) / 100
        return value.formatted(.number.precision(.fractionLength(2)).locale(locale)) + "%"
    }

    /// «1 245 / 10 000 ч». Числа группируются по текущей локали.
    static func hours(_ progress: ProgressSnapshot) -> String {
        let hours = progress.completedHours.formatted(.number)
        let goal = ProgressGoal.targetHours.formatted(.number)
        return String(localized: "\(hours) / \(goal) ч", comment: "Накопленные и целевые часы на главном экране и в виджете")
    }

    static func accessibilitySummary(_ progress: ProgressSnapshot) -> String {
        let percentText = percent(progress)
        let hours = progress.completedHours
        let goal = ProgressGoal.targetHours
        return String(localized: "Прогресс: \(percentText). Завершено часов: \(hours) из \(goal)")
    }

    /// «Выполнено 12,45 процента». Число с дробной частью требует родительного падежа единственного числа.
    static func spokenPercent(_ progress: ProgressSnapshot) -> String {
        let value = String(percent(progress).dropLast())
        return String(localized: "Выполнено \(value) процента")
    }

    /// «Накоплено 1 245 часов из 10 000». Формы множественного числа задаются в String Catalog.
    static func spokenHours(_ progress: ProgressSnapshot) -> String {
        let hours = progress.completedHours
        let goal = ProgressGoal.targetHours
        return String(localized: "Накоплено \(hours) часов из \(goal)", comment: "VoiceOver: накопленные часы, формы множественного числа")
    }
}
