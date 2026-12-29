//
//  WorkoutCalendarView.swift
//  FitnessWorkouts (iPhone / iPad)
//
//  A Garmin Connect–style month calendar with a Weekly Totals column. The layout adapts to the
//  space available:
//   • compact (iPhone portrait): colored blocks per workout; tap a day for its list.
//   • medium  (iPhone landscape, narrow iPad windows): workout titles and distance.
//   • full    (iPad): titles, distance and time in each day; distance, time and calories per week.
//

import SwiftUI
import UIKit

enum CalendarDensity {
    case compact, medium, full
}

private struct DaySelection: Identifiable {
    let day: Date
    var id: Date { day }
}

struct WorkoutCalendarView: View {
    @State private var model = CalendarMonthModel()
    @State private var selectedDay: DaySelection?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let density = density(for: geometry.size.width)
                let inset: CGFloat = density == .compact ? 6 : 16
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        CalendarHeader(model: model, density: density)
                        MonthGrid(model: model,
                                  density: density,
                                  width: geometry.size.width - inset * 2) { day in
                            selectedDay = DaySelection(day: day)
                        }
                        if let error = model.errorMessage {
                            Text("Couldn't read workouts from Health: \(error)")
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                        CategoryLegend(model: model)
                    }
                    .padding(.horizontal, inset)
                    .padding(.bottom, 24)
                }
                .refreshable { await model.load() }
                .simultaneousGesture(monthSwipe)
            }
            .navigationTitle("Calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    CategoryFilterMenu(model: model)
                }
            }
            .navigationDestination(for: CalendarWorkout.self) { workout in
                WorkoutDetailView(workout: workout)
            }
            .sheet(item: $selectedDay) { selection in
                DayWorkoutsSheet(day: selection.day, workouts: model.workouts(on: selection.day))
                    .presentationDetents([.medium, .large])
            }
        }
        .task(id: model.month) { await model.load() }
    }

    private func density(for width: CGFloat) -> CalendarDensity {
        if horizontalSizeClass == .regular, verticalSizeClass == .regular, width >= 700 { return .full }
        if width >= 560 { return .medium }
        return .compact
    }

    /// Swipe left/right to change month.
    private var monthSwipe: some Gesture {
        DragGesture(minimumDistance: 40)
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) * 2,
                      abs(value.translation.width) > 80 else { return }
                if value.translation.width < 0 { model.nextMonth() } else { model.previousMonth() }
            }
    }
}

// MARK: - Header

private struct CalendarHeader: View {
    let model: CalendarMonthModel
    let density: CalendarDensity
    @State private var showingPicker = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if density == .compact {
                // iPhone portrait: title on its own line, controls underneath, so nothing is cramped.
                HStack {
                    titleButton
                    Spacer()
                    if model.isLoading { ProgressView() }
                }
                HStack(spacing: 6) {
                    todayButton
                    Spacer()
                    navigationButtons
                }
            } else {
                HStack(spacing: 12) {
                    todayButton
                    navigationButtons
                    titleButton
                    Spacer()
                    if model.isLoading { ProgressView() }
                }
            }
            let totals = model.monthTotals
            Text("\(Fmt.miles(totals.miles)) mi · \(Fmt.duration(totals.duration)) · \(totals.count) workout\(totals.count == 1 ? "" : "s") this month")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .sheet(isPresented: $showingPicker) {
            MonthYearPicker(model: model)
        }
    }

    private var todayButton: some View {
        Button("Today") { model.goToToday() }
            .buttonStyle(.bordered)
            .controlSize(density == .compact ? .small : .regular)
    }

    /// « previous year, ‹ previous month, › next month, » next year
    private var navigationButtons: some View {
        HStack(spacing: density == .compact ? 4 : 8) {
            navButton("chevron.left.2", label: "Previous year") { model.previousYear() }
            navButton("chevron.left", label: "Previous month") { model.previousMonth() }
            navButton("chevron.right", label: "Next month") { model.nextMonth() }
            navButton("chevron.right.2", label: "Next year") { model.nextYear() }
        }
    }

    private func navButton(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .frame(minWidth: 32, minHeight: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }

    /// Tap the month name to jump to any month and year.
    private var titleButton: some View {
        Button {
            showingPicker = true
        } label: {
            HStack(spacing: 4) {
                Text(model.month.formatted(.dateTime.month(.wide).year()))
                    .font(density == .compact ? .headline : .title2.weight(.semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Choose a month and year")
    }
}

/// Pick a year with the arrows, then tap a month to go there.
private struct MonthYearPicker: View {
    let model: CalendarMonthModel
    @Environment(\.dismiss) private var dismiss
    @State private var year: Int

    init(model: CalendarMonthModel) {
        self.model = model
        _year = State(initialValue: model.displayedYear)
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                HStack(spacing: 28) {
                    Button { year -= 1 } label: {
                        Image(systemName: "chevron.left").frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Previous year")
                    Text(String(year))
                        .font(.title.weight(.bold))
                        .monospacedDigit()
                        .accessibilityAddTraits(.isHeader)
                    Button { year += 1 } label: {
                        Image(systemName: "chevron.right").frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Next year")
                }

                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(1...12, id: \.self) { monthNumber in
                        let selected = year == model.displayedYear && monthNumber == model.displayedMonth
                        Button {
                            model.goTo(year: year, month: monthNumber)
                            dismiss()
                        } label: {
                            Text(Calendar.current.shortMonthSymbols[monthNumber - 1])
                                .fontWeight(selected ? .bold : .regular)
                                .frame(maxWidth: .infinity, minHeight: 36)
                        }
                        .buttonStyle(.bordered)
                        .tint(selected ? Color.accentColor : Color.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding()
            .navigationTitle("Go to Month")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("This Month") {
                        model.goToToday()
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Grid

private struct MonthGrid: View {
    let model: CalendarMonthModel
    let density: CalendarDensity
    let width: CGFloat
    let onSelectDay: (Date) -> Void

    private var totalsWidth: CGFloat {
        switch density {
        case .compact: max(46, width * 0.15)
        case .medium: width * 0.14
        case .full: width * 0.13
        }
    }

    private var dayWidth: CGFloat { max((width - totalsWidth) / 7, 1) }

    private var minRowHeight: CGFloat {
        switch density {
        case .compact: 58
        case .medium: 74
        case .full: 112
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            weekdayHeader
            ForEach(model.weeks, id: \.self) { week in
                weekRow(week)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(.separator), lineWidth: 0.5))
    }

    private var weekdayHeader: some View {
        HStack(spacing: 0) {
            ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(density == .full ? .subheadline.weight(.semibold) : .caption.weight(.semibold))
                    .frame(width: dayWidth)
                    .padding(.vertical, 6)
            }
            Text(density == .full ? "Weekly Totals" : "Total")
                .font(density == .full ? .subheadline.weight(.semibold) : .caption.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: totalsWidth)
                .padding(.vertical, 6)
                .background(Color.totalsBackground)
        }
        .background(Color(.secondarySystemBackground))
    }

    private func weekRow(_ week: [Date]) -> some View {
        HStack(spacing: 0) {
            ForEach(week, id: \.self) { day in
                DayCell(day: day,
                        workouts: model.workouts(on: day),
                        inMonth: model.isInMonth(day),
                        density: density,
                        onSelectDay: onSelectDay)
                    .frame(width: dayWidth)
                    .frame(minHeight: minRowHeight, maxHeight: .infinity, alignment: .top)
                    .background(model.isInMonth(day) ? Color(.systemBackground) : Color(.secondarySystemBackground))
                    .overlay(alignment: .trailing) {
                        Rectangle().fill(Color(.separator)).frame(width: 0.5)
                    }
            }
            WeeklyTotalsCell(totals: model.totals(for: week), density: density)
                .frame(width: totalsWidth)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(Color.totalsBackground)
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .top) {
            Rectangle().fill(Color(.separator)).frame(height: 0.5)
        }
    }

    private var weekdaySymbols: [String] {
        let calendar = Calendar.current
        let symbols: [String]
        switch density {
        case .compact: symbols = calendar.veryShortWeekdaySymbols
        case .medium: symbols = calendar.shortWeekdaySymbols
        case .full: symbols = calendar.weekdaySymbols
        }
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }
}

private struct DayCell: View {
    let day: Date
    let workouts: [CalendarWorkout]
    let inMonth: Bool
    let density: CalendarDensity
    let onSelectDay: (Date) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: density == .compact ? 3 : 4) {
            dayNumber
            switch density {
            case .compact: compactBlocks
            case .medium: chips(limit: 3, detailed: false)
            case .full: chips(limit: nil, detailed: true)
            }
        }
        .padding(density == .compact ? 3 : 5)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture {
            if density == .compact, !workouts.isEmpty { onSelectDay(day) }
        }
        .opacity(inMonth ? 1 : 0.6)
        .accessibilityElement(children: density == .compact ? .ignore : .contain)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(density == .compact && !workouts.isEmpty ? .isButton : [])
    }

    private var isToday: Bool { Calendar.current.isDateInToday(day) }

    private var dayNumber: some View {
        Text(day.formatted(.dateTime.day()))
            .font(density == .full ? .title3 : .caption)
            .fontWeight(isToday ? .bold : .regular)
            .foregroundStyle(isToday ? Color.white : Color.primary)
            .padding(.horizontal, isToday ? 5 : 0)
            .background {
                if isToday { Capsule().fill(Color.accentColor) }
            }
    }

    /// iPhone portrait: one colored block per workout (like Apple Fitness), plus "+n".
    @ViewBuilder
    private var compactBlocks: some View {
        ForEach(workouts.prefix(4)) { workout in
            RoundedRectangle(cornerRadius: 2)
                .fill(workout.category.color)
                .frame(height: 7)
        }
        if workouts.count > 4 {
            Text("+\(workouts.count - 4)")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func chips(limit: Int?, detailed: Bool) -> some View {
        let shown = limit.map { Array(workouts.prefix($0)) } ?? workouts
        ForEach(shown) { workout in
            NavigationLink(value: workout) {
                WorkoutChip(workout: workout, detailed: detailed)
            }
            .buttonStyle(.plain)
        }
        if let limit, workouts.count > limit {
            Button("+\(workouts.count - limit) more") { onSelectDay(day) }
                .font(.caption2)
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
        }
    }

    private var accessibilityText: String {
        let date = day.formatted(.dateTime.weekday(.wide).month(.wide).day())
        guard !workouts.isEmpty else { return "\(date), no workouts" }
        let list = workouts.map { "\($0.title) \($0.shortSummary)" }.joined(separator: ", ")
        return "\(date): \(list)"
    }
}

/// A workout inside a day cell: colored left bar, icon, title and (when there is room) distance/time.
private struct WorkoutChip: View {
    let workout: CalendarWorkout
    let detailed: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            Image(systemName: workout.category.systemImage)
                .font(detailed ? .caption : .caption2)
                .foregroundStyle(workout.category.color)
            VStack(alignment: .leading, spacing: 1) {
                Text(workout.title)
                    .font(detailed ? .caption.weight(.medium) : .caption2.weight(.medium))
                    .lineLimit(detailed ? 2 : 1)
                Text(detailed ? workout.summaryLine : workout.shortSummary)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(detailed ? 2 : 1)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
        .padding(.leading, 6)
        .padding(.trailing, 2)
        .background(Color(.systemBackground))
        .overlay(alignment: .leading) {
            Rectangle().fill(workout.category.color).frame(width: 3)
        }
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(.separator), lineWidth: 0.5))
        .contentShape(Rectangle())
    }
}

private struct WeeklyTotalsCell: View {
    let totals: WorkoutTotals
    let density: CalendarDensity

    var body: some View {
        VStack(alignment: .leading, spacing: density == .full ? 8 : 2) {
            switch density {
            case .compact:
                Text(totals.count == 0 ? "–" : Fmt.miles(totals.miles))
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if totals.count > 0 {
                    Text("mi").font(.system(size: 9))
                }
            case .medium:
                Text("\(Fmt.miles(totals.miles)) mi")
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(Fmt.duration(totals.duration))
                    .font(.caption2)
                Text("\(totals.count) workout\(totals.count == 1 ? "" : "s")")
                    .font(.caption2)
                    .opacity(0.8)
            case .full:
                total("Distance:", "\(Fmt.miles(totals.miles, digits: 2)) mi")
                total("Time:", Fmt.duration(totals.duration))
                total("Calories:", Int(totals.kilocalories.rounded()).formatted())
            }
        }
        .foregroundStyle(.white)
        .padding(density == .compact ? 4 : 8)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Week total \(Fmt.miles(totals.miles)) miles, \(Fmt.duration(totals.duration))")
    }

    private func total(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.subheadline.weight(.bold))
            Text(value).font(.subheadline).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

// MARK: - Filter & legend

private struct CategoryFilterMenu: View {
    let model: CalendarMonthModel

    var body: some View {
        Menu {
            ForEach(WorkoutCategory.allCases) { category in
                Toggle(isOn: Binding(
                    get: { !model.hiddenCategories.contains(category) },
                    set: { model.setCategory(category, visible: $0) }
                )) {
                    Label(category.title, systemImage: category.systemImage)
                }
            }
            if !model.hiddenCategories.isEmpty {
                Divider()
                Button("Show All") { model.hiddenCategories = [] }
            }
        } label: {
            Label("Filter by Category",
                  systemImage: model.hiddenCategories.isEmpty
                      ? "line.3.horizontal.decrease.circle"
                      : "line.3.horizontal.decrease.circle.fill")
        }
    }
}

private struct CategoryLegend: View {
    let model: CalendarMonthModel

    var body: some View {
        let visible = WorkoutCategory.allCases.filter { !model.hiddenCategories.contains($0) }
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { items(visible) }
            VStack(alignment: .leading, spacing: 4) { items(visible) }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private func items(_ categories: [WorkoutCategory]) -> some View {
        ForEach(categories) { category in
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 2).fill(category.color).frame(width: 10, height: 10)
                Text(category.title)
            }
        }
    }
}

// MARK: - Day sheet

private struct DayWorkoutsSheet: View {
    let day: Date
    let workouts: [CalendarWorkout]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(workouts) { workout in
                NavigationLink(value: workout) {
                    HStack(spacing: 12) {
                        Image(systemName: workout.category.systemImage)
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(workout.category.color, in: RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(workout.title).font(.headline)
                            Text("\(workout.start.formatted(date: .omitted, time: .shortened)) · \(workout.summaryLine)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle(day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: CalendarWorkout.self) { workout in
                WorkoutDetailView(workout: workout)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private extension Color {
    /// The dark-gray Weekly Totals column, as in Garmin Connect.
    static let totalsBackground = Color(white: 0.42)
}

#Preview {
    WorkoutCalendarView()
}
