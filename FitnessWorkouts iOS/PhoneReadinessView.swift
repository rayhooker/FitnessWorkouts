//
//  PhoneReadinessView.swift
//  FitnessWorkouts (iPhone)
//

import Charts
import SwiftUI

/// Compact readiness card for the top of the main list.
struct ReadinessCard: View {
    let readiness: ReadinessResult?

    var body: some View {
        if let readiness {
            HStack(spacing: 16) {
                ReadinessRing(readiness: readiness, lineWidth: 8)
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Readiness")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(readiness.statusTitle)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(readiness.statusColor)
                    Text(readiness.isCalibrating
                         ? readiness.calibrationText
                         : (readiness.status?.guidance ?? ""))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 4)
        } else {
            Label("Readiness needs sleep and HRV access in Health.", systemImage: "heart.text.square")
                .foregroundStyle(.secondary)
        }
    }
}

struct ReadinessRing: View {
    let readiness: ReadinessResult
    var lineWidth: CGFloat = 8

    var body: some View {
        ZStack {
            Circle().stroke(readiness.statusColor.opacity(0.2), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: readiness.gaugeValue)
                .stroke(readiness.statusColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(readiness.scoreText)
                .font(.system(.title2, design: .rounded).weight(.bold))
                .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Readiness \(readiness.scoreText), \(readiness.statusTitle)")
    }
}

/// Full readiness breakdown with the 30-night HRV chart.
struct PhoneReadinessDetailView: View {
    let readiness: ReadinessResult

    var body: some View {
        List {
            Section {
                ReadinessCard(readiness: readiness)
                if readiness.unusuallyHighHRV {
                    Label("HRV is far above your baseline. If you feel run down, this can be a sign of deep fatigue rather than great recovery.",
                          systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            Section("Overnight HRV (last 30 nights)") {
                HRVChart(readiness: readiness)
                    .frame(height: 180)
                    .padding(.vertical, 6)
            }

            Section("Heart Rate Variability") {
                LabeledContent("Last night", value: ReadinessResult.ms(readiness.lastNightHRV))
                LabeledContent("7-day average", value: ReadinessResult.ms(readiness.weekHRV))
                LabeledContent("60-day baseline", value: ReadinessResult.ms(readiness.baselineHRV))
                LabeledContent("Your normal range",
                               value: "\(ReadinessResult.ms(readiness.normalHRVLow)) – \(ReadinessResult.ms(readiness.normalHRVHigh))")
            }

            Section("Resting Heart Rate") {
                LabeledContent("Last night", value: ReadinessResult.bpm(readiness.lastRestingHR))
                LabeledContent("7-day average", value: ReadinessResult.bpm(readiness.weekRestingHR))
                LabeledContent("60-day baseline", value: ReadinessResult.bpm(readiness.baselineRestingHR))
            }

            Section {
                LabeledContent("Nights in baseline", value: "\(readiness.baselineNights)")
                LabeledContent("Nights this week", value: "\(readiness.weekNights)")
                if let z = readiness.zScore {
                    LabeledContent("Z-score", value: z.formatted(.number.precision(.fractionLength(2))))
                }
                LabeledContent("Calculated", value: readiness.computedAt.formatted(date: .abbreviated, time: .shortened))
            } header: {
                Text("Details")
            } footer: {
                Text("Training guidance, not medical advice.")
            }

            Section {
                NavigationLink {
                    AboutReadinessView()
                } label: {
                    Label("About this score", systemImage: "info.circle")
                }
            } footer: {
                Text("How the score is calculated, what it means, and the research it's based on.")
            }
        }
        .navigationTitle("Readiness")
    }
}

struct HRVChart: View {
    let readiness: ReadinessResult

    var body: some View {
        let nights = readiness.recentNights
        Chart {
            if let low = readiness.normalHRVLow, let high = readiness.normalHRVHigh,
               let first = nights.first?.night, let last = nights.last?.night {
                RectangleMark(xStart: .value("Start", first),
                              xEnd: .value("End", last),
                              yStart: .value("Low", low),
                              yEnd: .value("High", high))
                    .foregroundStyle(Color.teal.opacity(0.15))
            }
            if let baseline = readiness.baselineHRV {
                RuleMark(y: .value("Baseline", baseline))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(.secondary)
            }
            ForEach(nights) { night in
                LineMark(x: .value("Night", night.night, unit: .day),
                         y: .value("HRV", night.hrvMilliseconds))
                    .foregroundStyle(Color.accentColor)
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Night", night.night, unit: .day),
                          y: .value("HRV", night.hrvMilliseconds))
                    .foregroundStyle(Color.accentColor)
                    .symbolSize(18)
            }
        }
        .chartYAxisLabel("ms")
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .overlay {
            if nights.isEmpty {
                Text("No overnight HRV yet").foregroundStyle(.secondary)
            }
        }
        .accessibilityLabel("Overnight HRV for the last 30 nights, with your normal range shaded")
    }
}

#Preview {
    NavigationStack {
        PhoneReadinessDetailView(readiness: SampleData.readiness())
    }
}
