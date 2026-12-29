//
//  PhoneWeekDetailView.swift
//  FitnessWorkouts (iPhone / iPad)
//
//  Drill-down from the Summary tab: a week's runs (plus any other workouts), each opening the same
//  workout details screen used by the Calendar tab.
//

import Charts
import SwiftUI

enum PhoneRoute: Hashable {
    case week(Date)
    case workout(UUID)
}

struct PhoneWeekDetailView: View {
    let weekStart: Date

    @State private var workouts: [CalendarWorkout] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    private var calendar: Calendar { .current }
    private var weekEnd: Date { calendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart }
    private var runs: [CalendarWorkout] { workouts.filter { $0.category == .run } }
    private var otherWorkouts: [CalendarWorkout] { workouts.filter { $0.category != .run } }
    private var runTotals: WorkoutTotals { WorkoutTotals(runs) }

    private var days: [Date] {
        (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Fmt.weekRange(start: weekStart, end: weekEnd))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Fmt.miles(runTotals.miles))
                            .font(.system(size: 44, weight: .bold, design: .rounded))
                            .foregroundStyle(.tint)
                        Text("mi").font(.title3)
                    }
                    HStack(spacing: 16) {
                        stat("Runs", "\(runTotals.count)")
                        stat("Time", Fmt.duration(runTotals.duration))
                        stat("Avg Pace", averagePace)
                    }
                }
                .padding(.vertical, 4)
            }

            if !runs.isEmpty {
                Section("Miles per Day") {
                    Chart(days, id: \.self) { day in
                        BarMark(x: .value("Day", day, unit: .day),
                                y: .value("Miles", miles(on: day)))
                            .foregroundStyle(Color.accentColor)
                            .cornerRadius(3)
                    }
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day)) { _ in
                            AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
                        }
                    }
                    .frame(height: 140)
                    .padding(.vertical, 6)
                    .accessibilityLabel("Running miles per day for this week")
                }
            }

            Section("Runs") {
                if isLoading {
                    ProgressView()
                } else if runs.isEmpty {
                    Text("No runs this week").foregroundStyle(.secondary)
                } else {
                    ForEach(runs) { workout in
                        NavigationLink(value: workout) {
                            WorkoutListRow(workout: workout)
                        }
                    }
                }
            }

            if !otherWorkouts.isEmpty {
                Section("Other Workouts") {
                    ForEach(otherWorkouts) { workout in
                        NavigationLink(value: workout) {
                            WorkoutListRow(workout: workout)
                        }
                    }
                }
            }

            if let errorMessage {
                Section {
                    Text("Couldn't read workouts from Health: \(errorMessage)")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Week of \(weekStart.formatted(.dateTime.month(.abbreviated).day()))")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: weekStart) { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        let service = WorkoutCalendarService()
        do {
            try await service.requestAuthorization()
            workouts = try await service.fetchWorkouts(from: weekStart, to: weekEnd)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func miles(on day: Date) -> Double {
        runs.filter { calendar.isDate($0.start, inSameDayAs: day) }
            .reduce(0) { $0 + ($1.distanceMiles ?? 0) }
    }

    private var averagePace: String {
        guard runTotals.miles > 0.01 else { return "--" }
        return "\(Fmt.pace(runTotals.duration / runTotals.miles)) /mi"
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }
}

/// A workout in a list: colored icon, title, day and time, distance and duration.
struct WorkoutListRow: View {
    let workout: CalendarWorkout

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: workout.category.systemImage)
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(workout.category.color, in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.title).font(.headline)
                Text("\(workout.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())), \(workout.start.formatted(date: .omitted, time: .shortened)) · \(workout.summaryLine)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Opens a workout by its Health ID, then shows the shared details screen.
struct WorkoutDetailLoader: View {
    let workoutID: UUID
    @State private var workout: CalendarWorkout?
    @State private var notFound = false

    var body: some View {
        Group {
            if let workout {
                WorkoutDetailView(workout: workout)
            } else if notFound {
                ContentUnavailableView("Workout Not Found",
                                       systemImage: "figure.run",
                                       description: Text("It may have been deleted from Health."))
            } else {
                ProgressView()
            }
        }
        .task(id: workoutID) {
            workout = await WorkoutCalendarService().fetchWorkout(id: workoutID)
            notFound = workout == nil
        }
    }
}

#Preview {
    NavigationStack {
        PhoneWeekDetailView(weekStart: MileageCalculator.weekStart(for: .now))
    }
}
