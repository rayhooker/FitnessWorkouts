//
//  WorkoutDetailView.swift
//  FitnessWorkouts (iPhone / iPad)
//

import Charts
import SwiftUI

struct WorkoutDetailView: View {
    let workout: CalendarWorkout
    @State private var heartRates: [HeartRatePoint] = []
    @State private var splitResult: SplitResult?

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: workout.category.systemImage)
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 52)
                        .background(workout.category.color, in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(workout.title)
                            .font(.title3.weight(.semibold))
                        Text(workout.start.formatted(date: .complete, time: .shortened))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Summary") {
                if let miles = workout.distanceMiles {
                    LabeledContent("Distance", value: "\(Fmt.miles(miles, digits: 2)) mi")
                }
                LabeledContent("Time", value: Fmt.duration(workout.duration))
                if workout.category.usesPace, let pace = workout.paceSecondsPerMile {
                    LabeledContent("Avg Pace", value: "\(Fmt.pace(pace)) /mi")
                } else if let speed = workout.speedMph {
                    LabeledContent("Avg Speed", value: "\(speed.formatted(.number.precision(.fractionLength(1)))) mph")
                }
                if let kcal = workout.activeKilocalories {
                    LabeledContent("Active Calories", value: "\(Int(kcal.rounded()))")
                }
                if let hr = workout.averageHeartRate {
                    LabeledContent("Avg Heart Rate", value: "\(Int(hr.rounded())) bpm")
                }
                if let maxHR = heartRates.map(\.bpm).max() {
                    LabeledContent("Max Heart Rate", value: "\(Int(maxHR.rounded())) bpm")
                }
            }

            if let splitResult, splitResult.source != .notApplicable {
                if splitResult.splits.isEmpty {
                    Section("Splits") {
                        Text(unavailableText(splitResult.source))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section {
                        SplitsTable(splits: splitResult.splits, showPace: workout.category.usesPace)
                    } header: {
                        Text("Splits")
                    } footer: {
                        Text(splitResult.source == .route
                             ? "Moving time per mile, calculated from the GPS route. Pauses aren't counted."
                             : "Moving time per mile, calculated from the distance recorded during the workout. Pauses aren't counted.")
                    }
                }
            }

            if !heartRates.isEmpty {
                Section("Heart Rate") {
                    Chart(heartRates) { point in
                        LineMark(x: .value("Time", point.date),
                                 y: .value("BPM", point.bpm))
                            .foregroundStyle(.red)
                            .interpolationMethod(.monotone)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                            AxisGridLine()
                            AxisValueLabel(format: .dateTime.hour().minute())
                        }
                    }
                    .frame(height: 170)
                    .padding(.vertical, 6)
                    .accessibilityLabel("Heart rate during the workout")
                }
            }

            Section("Details") {
                LabeledContent("Start", value: workout.start.formatted(date: .omitted, time: .shortened))
                LabeledContent("End", value: workout.end.formatted(date: .omitted, time: .shortened))
                LabeledContent("Type", value: "\(workout.category.title)\(workout.isIndoor ? " · Indoor" : "")")
                LabeledContent("Recorded by", value: workout.sourceName)
            }
        }
        .navigationTitle(workout.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: workout.id) {
            let service = WorkoutCalendarService()
            heartRates = await service.heartRateSamples(for: workout)
            splitResult = await service.splits(for: workout, heartRates: heartRates)
        }
    }
}

private func unavailableText(_ source: SplitResult.Source) -> String {
    switch source {
    case .evenlySpread:
        "The app that saved this workout recorded its distance as one total, so real per-mile splits aren't available. Every mile would show the same average pace."
    default:
        "No per-mile data for this workout. Splits need second-by-second distance (recorded by Apple Watch) or a GPS route from the app that tracked it."
    }
}

/// Mile | Time | Pace (or Speed) | Avg HR, with the fastest full split highlighted.
private struct SplitsTable: View {
    let splits: [WorkoutSplit]
    let showPace: Bool

    private var fastestIndex: Int? {
        splits.filter { !$0.isPartial }.min { $0.paceSecondsPerMile < $1.paceSecondsPerMile }?.index
    }

    var body: some View {
        Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 8) {
            GridRow {
                Text("Mile").gridColumnAlignment(.leading)
                Text("Time")
                Text(showPace ? "Pace" : "Speed")
                Text("Avg HR")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)

            Divider().gridCellUnsizedAxes(.horizontal)

            ForEach(splits) { split in
                let fastest = split.index == fastestIndex && splits.count > 1
                GridRow {
                    Text(split.isPartial ? Fmt.miles(split.distanceMiles, digits: 2) : "\(split.index)")
                        .gridColumnAlignment(.leading)
                    Text(Fmt.duration(split.duration))
                    Text(showPace
                         ? "\(Fmt.pace(split.paceSecondsPerMile)) /mi"
                         : "\(split.speedMph.formatted(.number.precision(.fractionLength(1)))) mph")
                    Text(split.averageHeartRate.map { "\(Int($0.rounded()))" } ?? "--")
                }
                .font(.subheadline.monospacedDigit())
                .fontWeight(fastest ? .semibold : .regular)
                .foregroundStyle(fastest ? Color.accentColor : Color.primary)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(accessibilityText(split, fastest: fastest))
            }
        }
        .padding(.vertical, 4)
    }

    private func accessibilityText(_ split: WorkoutSplit, fastest: Bool) -> String {
        let label = split.isPartial ? "Final \(Fmt.miles(split.distanceMiles, digits: 2)) miles" : "Mile \(split.index)"
        var text = "\(label), \(Fmt.duration(split.duration))"
        if showPace { text += ", pace \(Fmt.pace(split.paceSecondsPerMile)) per mile" }
        if let hr = split.averageHeartRate { text += ", heart rate \(Int(hr.rounded()))" }
        if fastest { text += ", fastest" }
        return text
    }
}
