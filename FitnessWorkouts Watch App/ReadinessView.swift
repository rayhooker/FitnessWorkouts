//
//  ReadinessView.swift
//  FitnessWorkouts Watch App
//
//  Readiness is calculated on the iPhone (which has the 60-day HRV history) and sent with the runs.
//

import SwiftUI

/// Row on the main screen.
struct ReadinessRow: View {
    let readiness: ReadinessResult?

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().stroke(color.opacity(0.25), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: current?.gaugeValue ?? 0)
                    .stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(current?.scoreText ?? "--")
                    .font(.system(.footnote, design: .rounded).weight(.bold))
                    .monospacedDigit()
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 1) {
                Text("Readiness")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(color)
            }
            .multilineTextAlignment(.leading)
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// Hide results more than a day old.
    private var current: ReadinessResult? {
        guard let readiness, readiness.isCurrent() else { return nil }
        return readiness
    }

    private var title: String {
        guard let readiness else { return "Open iPhone app" }
        return readiness.isCurrent() ? readiness.statusTitle : "Waiting for today"
    }

    private var color: Color { current?.statusColor ?? .gray }
}

struct ReadinessDetailView: View {
    @Environment(MileageViewModel.self) private var model

    var body: some View {
        ScrollView {
            if let readiness = model.readiness {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Spacer()
                        ZStack {
                            Circle().stroke(readiness.statusColor.opacity(0.25), lineWidth: 8)
                            Circle()
                                .trim(from: 0, to: readiness.gaugeValue)
                                .stroke(readiness.statusColor,
                                        style: StrokeStyle(lineWidth: 8, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            VStack(spacing: 0) {
                                Text(readiness.scoreText)
                                    .font(.system(size: 30, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                Text(readiness.statusTitle)
                                    .font(.caption2)
                                    .foregroundStyle(readiness.statusColor)
                            }
                        }
                        .frame(width: 92, height: 92)
                        Spacer()
                    }

                    Text(readiness.isCalibrating
                         ? readiness.calibrationText
                         : (readiness.status?.guidance ?? ""))
                        .font(.footnote)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    if readiness.unusuallyHighHRV {
                        Text("HRV is far above baseline. If you feel run down, take it easy.")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    StatGrid(items: [
                        ("HRV last night", ReadinessResult.ms(readiness.lastNightHRV)),
                        ("HRV 7-day", ReadinessResult.ms(readiness.weekHRV)),
                        ("Normal HRV", normalRange(readiness)),
                        ("Resting HR", ReadinessResult.bpm(readiness.lastRestingHR ?? readiness.weekRestingHR)),
                    ])

                    Text("Updated \(readiness.computedAt.formatted(.relative(presentation: .named)))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if !readiness.isCurrent() {
                        Text("Open FitnessWorkouts on your iPhone after waking to get today's score.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    aboutLink
                }
                .padding(.horizontal, 4)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Open FitnessWorkouts on your iPhone and allow Sleep, Heart Rate Variability and Resting Heart Rate to see your readiness score.")
                        .font(.footnote)
                        .multilineTextAlignment(.leading)
                    aboutLink
                }
                .padding(.horizontal, 4)
            }
        }
        .navigationTitle("Readiness")
    }

    private var aboutLink: some View {
        NavigationLink {
            AboutReadinessWatchView()
        } label: {
            Label("About this score", systemImage: "info.circle")
                .font(.footnote)
        }
        .padding(.top, 4)
    }

    private func normalRange(_ r: ReadinessResult) -> String {
        guard let low = r.normalHRVLow, let high = r.normalHRVHigh else { return "--" }
        return "\(Int(low.rounded()))–\(Int(high.rounded()))"
    }
}

#Preview {
    NavigationStack {
        ReadinessDetailView()
    }
    .environment(MileageViewModel(previewRuns: SampleData.runs()))
}
