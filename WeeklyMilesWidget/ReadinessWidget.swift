//
//  ReadinessWidget.swift
//  WeeklyMilesWidget
//
//  Watch face / Smart Stack widget showing the readiness score the iPhone app calculated
//  from overnight HRV and resting heart rate. Tapping it opens the Readiness screen.
//

import SwiftUI
import WidgetKit

struct ReadinessEntry: TimelineEntry {
    let date: Date
    /// nil when there is no score yet, or the last one is more than a day old.
    let readiness: ReadinessResult?
}

struct ReadinessProvider: TimelineProvider {
    func placeholder(in context: Context) -> ReadinessEntry {
        ReadinessEntry(date: .now, readiness: SampleData.readiness())
    }

    func getSnapshot(in context: Context, completion: @escaping (ReadinessEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : Self.currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ReadinessEntry>) -> Void) {
        // The watch app reloads widgets whenever the iPhone sends a new score; also check hourly
        // so a stale score is hidden after a day.
        let next = Date.now.addingTimeInterval(60 * 60)
        completion(Timeline(entries: [Self.currentEntry()], policy: .after(next)))
    }

    private static func currentEntry() -> ReadinessEntry {
        let stored = MileageStore.loadReadiness()
        return ReadinessEntry(date: .now, readiness: stored?.isCurrent() == true ? stored : nil)
    }
}

struct ReadinessWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ReadinessEntry

    private var score: String { entry.readiness?.scoreText ?? "--" }
    private var title: String { entry.readiness?.statusTitle ?? "No data" }
    private var progress: Double { entry.readiness?.gaugeValue ?? 0 }
    private var color: Color { entry.readiness?.statusColor ?? .gray }

    var body: some View {
        content
            .containerBackground(for: .widget) { Color.clear }
            .widgetURL(DeepLink.readiness)
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: progress) {
                Image(systemName: "heart.fill")
            } currentValueLabel: {
                Text(score)
            }
            .gaugeStyle(.accessoryCircular)
            .tint(color)
            .widgetAccentable()
            .accessibilityLabel("Readiness \(score), \(title)")

        case .accessoryCorner:
            Text(score)
                .font(.system(.title3, design: .rounded).weight(.semibold))
                .widgetCurvesContent()
                .widgetLabel {
                    Gauge(value: progress) {
                        Text("RDY")
                    } currentValueLabel: {
                        Text(score)
                    } minimumValueLabel: {
                        Text("0")
                    } maximumValueLabel: {
                        Text("100")
                    }
                    .tint(color)
                }

        case .accessoryInline:
            Label("Readiness \(score) · \(title)", systemImage: "heart.fill")

        default:
            rectangular
        }
    }

    private var rectangular: some View {
        HStack(spacing: 8) {
            Gauge(value: progress) {
                EmptyView()
            } currentValueLabel: {
                Text(score)
            }
            .gaugeStyle(.accessoryCircular)
            .tint(color)
            .widgetAccentable()

            VStack(alignment: .leading, spacing: 1) {
                Text("READINESS")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(color)
                    .widgetAccentable()
                Text(title)
                    .font(.headline)
                if let readiness = entry.readiness, !readiness.isCalibrating {
                    Text("HRV \(ReadinessResult.ms(readiness.weekHRV)) · RHR \(ReadinessResult.bpm(readiness.weekRestingHR))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else if let readiness = entry.readiness {
                    Text(readiness.calibrationText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else {
                    Text("Open the iPhone app")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

struct ReadinessWidget: Widget {
    let kind = "ReadinessWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ReadinessProvider()) { entry in
            ReadinessWidgetView(entry: entry)
        }
        .configurationDisplayName("Readiness")
        .description("Today's readiness score from overnight HRV and resting heart rate.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryCorner, .accessoryInline])
    }
}

#Preview("Readiness Rectangular", as: .accessoryRectangular) {
    ReadinessWidget()
} timeline: {
    ReadinessEntry(date: .now, readiness: SampleData.readiness())
}

#Preview("Readiness Circular", as: .accessoryCircular) {
    ReadinessWidget()
} timeline: {
    ReadinessEntry(date: .now, readiness: SampleData.readiness())
}
