//
//  CalendarMonthModel.swift
//  FitnessWorkouts (iPhone / iPad)
//

import Foundation
import Observation

@Observable
final class CalendarMonthModel {
    private(set) var month: Date
    private(set) var weeks: [[Date]] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    /// Categories turned off in the filter. Saved between launches.
    var hiddenCategories: Set<WorkoutCategory> {
        didSet {
            UserDefaults.standard.set(hiddenCategories.map(\.rawValue), forKey: Self.hiddenKey)
        }
    }

    private var byDay: [Date: [CalendarWorkout]] = [:]
    /// Already-loaded months, so flipping back and forth is instant.
    private var cache: [Date: [CalendarWorkout]] = [:]
    private let calendar = Calendar.current
    private let service = WorkoutCalendarService()
    private static let hiddenKey = "calendar.hiddenCategories"

    init(today: Date = .now) {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .month, for: today)?.start ?? cal.startOfDay(for: today)
        self.month = start
        let saved = UserDefaults.standard.stringArray(forKey: Self.hiddenKey) ?? []
        self.hiddenCategories = Set(saved.compactMap(WorkoutCategory.init(rawValue:)))
        self.weeks = Self.makeWeeks(for: start, calendar: cal)
    }

    // MARK: Queries for the views

    func workouts(on day: Date) -> [CalendarWorkout] {
        (byDay[calendar.startOfDay(for: day)] ?? []).filter { !hiddenCategories.contains($0.category) }
    }

    func isInMonth(_ day: Date) -> Bool {
        calendar.isDate(day, equalTo: month, toGranularity: .month)
    }

    func totals(for week: [Date]) -> WorkoutTotals {
        WorkoutTotals(week.flatMap { workouts(on: $0) })
    }

    var monthTotals: WorkoutTotals {
        WorkoutTotals(weeks.joined().filter { isInMonth($0) }.flatMap { workouts(on: $0) })
    }

    func setCategory(_ category: WorkoutCategory, visible: Bool) {
        if visible { hiddenCategories.remove(category) } else { hiddenCategories.insert(category) }
    }

    // MARK: Navigation

    func previousMonth() { move(by: -1) }
    func nextMonth() { move(by: 1) }
    func previousYear() { move(by: -12) }
    func nextYear() { move(by: 12) }

    var displayedYear: Int { calendar.component(.year, from: month) }
    var displayedMonth: Int { calendar.component(.month, from: month) }

    /// Jump straight to a month (1–12) in any year.
    func goTo(year: Int, month monthNumber: Int) {
        guard let target = calendar.date(from: DateComponents(year: year, month: monthNumber, day: 1)) else { return }
        show(target)
    }

    func goToToday() {
        let start = calendar.dateInterval(of: .month, for: .now)?.start ?? month
        show(start)
    }

    private func move(by months: Int) {
        guard let target = calendar.date(byAdding: .month, value: months, to: month) else { return }
        show(target)
    }

    private func show(_ start: Date) {
        month = start
        weeks = Self.makeWeeks(for: start, calendar: calendar)
        byDay = group(cache[start] ?? [])
    }

    // MARK: Loading

    func load() async {
        let requested = month
        guard let first = weeks.first?.first, let last = weeks.last?.last,
              let end = calendar.date(byAdding: .day, value: 1, to: last) else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try await service.requestAuthorization()
            let workouts = try await service.fetchWorkouts(from: first, to: end)
            cache[requested] = workouts
            if requested == month {
                byDay = group(workouts)
                errorMessage = nil
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func group(_ workouts: [CalendarWorkout]) -> [Date: [CalendarWorkout]] {
        Dictionary(grouping: workouts) { calendar.startOfDay(for: $0.start) }
    }

    /// Whole weeks covering the month, starting on the user's first weekday (Sunday in the US).
    static func makeWeeks(for month: Date, calendar: Calendar) -> [[Date]] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: month),
              let firstWeek = calendar.dateInterval(of: .weekOfYear, for: monthInterval.start),
              let lastWeek = calendar.dateInterval(of: .weekOfYear,
                                                   for: monthInterval.end.addingTimeInterval(-1)) else { return [] }
        var weeks: [[Date]] = []
        var day = firstWeek.start
        while day < lastWeek.end {
            var week: [Date] = []
            for _ in 0..<7 {
                week.append(day)
                day = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)
            }
            weeks.append(week)
        }
        return weeks
    }
}
