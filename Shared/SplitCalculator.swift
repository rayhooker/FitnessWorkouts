//
//  SplitCalculator.swift
//  Per-mile splits from a workout's distance samples. Pure logic (no HealthKit) so it can be tested.
//
//  Apple's guidance: workout segment events aren't reliable mile splits, so compute them from the
//  distance samples associated with the workout. Each sample covers a short time span; distance is
//  assumed to accrue evenly within it, and time inside pause intervals isn't counted.
//

import Foundation

nonisolated struct WorkoutSplit: Identifiable, Hashable, Sendable {
    /// 1-based split number.
    let index: Int
    /// 1.0 for full splits; the final split may be partial.
    let distanceMiles: Double
    let start: Date
    let end: Date
    /// Moving time (pauses excluded).
    let duration: TimeInterval
    let averageHeartRate: Double?

    var id: Int { index }
    var isPartial: Bool { distanceMiles < 0.995 }
    var paceSecondsPerMile: TimeInterval { distanceMiles > 0 ? duration / distanceMiles : 0 }
    var speedMph: Double { duration > 0 ? distanceMiles / (duration / 3600) : 0 }
}

nonisolated struct DistanceSampleSpan: Sendable {
    let start: Date
    let end: Date
    let miles: Double
}

nonisolated enum SplitCalculator {
    /// Final partial splits shorter than this are dropped (GPS noise at the end of a run).
    static let minimumPartialMiles = 0.05

    static func splits(samples: [DistanceSampleSpan],
                       paused: [DateInterval] = [],
                       heartRates: [(date: Date, bpm: Double)] = [],
                       splitMiles: Double = 1.0) -> [WorkoutSplit] {
        let sorted = samples.filter { $0.miles > 0 }.sorted { $0.start < $1.start }
        guard let first = sorted.first, splitMiles > 0 else { return [] }

        var results: [WorkoutSplit] = []
        var splitStart = first.start
        var accumulated = 0.0
        var lastEnd = first.start

        func close(at end: Date, miles: Double) {
            let duration = movingTime(from: splitStart, to: end, paused: paused)
            let hr = averageHeartRate(heartRates, from: splitStart, to: end)
            results.append(WorkoutSplit(index: results.count + 1, distanceMiles: miles,
                                        start: splitStart, end: end, duration: duration,
                                        averageHeartRate: hr))
            splitStart = end
        }

        for sample in sorted {
            let end = max(sample.end, sample.start)
            var remaining = sample.miles
            var segmentStart = sample.start
            // Distance per second within this sample.
            let span = end.timeIntervalSince(sample.start)

            while remaining > 0 {
                let needed = splitMiles - accumulated
                if remaining >= needed {
                    // Time at which the split boundary is crossed inside this sample.
                    let fraction = needed / remaining
                    let crossing = span > 0
                        ? segmentStart.addingTimeInterval(end.timeIntervalSince(segmentStart) * fraction)
                        : end
                    close(at: crossing, miles: splitMiles)
                    accumulated = 0
                    remaining -= needed
                    segmentStart = crossing
                    if remaining < 1e-9 { remaining = 0 }
                } else {
                    accumulated += remaining
                    remaining = 0
                }
            }
            lastEnd = max(lastEnd, end)
        }

        if accumulated >= minimumPartialMiles {
            close(at: lastEnd, miles: accumulated)
        }
        return results
    }

    /// Whether distance samples carry real pace detail. Apps that import workouts often save the
    /// distance as one total or as chunks at a single constant speed; splits computed from those
    /// would all be identical, so they shouldn't be shown as real splits.
    static func hasPaceDetail(_ samples: [DistanceSampleSpan]) -> Bool {
        let speeds = samples.compactMap { sample -> Double? in
            let seconds = sample.end.timeIntervalSince(sample.start)
            guard seconds > 0, sample.miles > 0 else { return nil }
            return sample.miles / seconds
        }
        guard speeds.count >= 3 else { return false }
        let mean = speeds.reduce(0, +) / Double(speeds.count)
        guard mean > 0 else { return false }
        let variance = speeds.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(speeds.count)
        // Coefficient of variation below 1% means every sample has essentially the same speed.
        return variance.squareRoot() / mean >= 0.01
    }

    /// Turns a GPS route into distance spans between consecutive points, scaled so the total
    /// matches the workout's recorded distance when the two are close.
    static func spans(fromRoute points: [(date: Date, metersFromPrevious: Double)],
                      workoutMiles: Double?) -> [DistanceSampleSpan] {
        guard points.count >= 2 else { return [] }
        var spans: [DistanceSampleSpan] = []
        for i in 1..<points.count {
            let miles = points[i].metersFromPrevious / 1609.344
            guard miles > 0, points[i].date > points[i - 1].date else { continue }
            spans.append(DistanceSampleSpan(start: points[i - 1].date, end: points[i].date, miles: miles))
        }
        let total = spans.reduce(0) { $0 + $1.miles }
        if let workoutMiles, total > 0 {
            let scale = workoutMiles / total
            if (0.85...1.15).contains(scale) {
                spans = spans.map { DistanceSampleSpan(start: $0.start, end: $0.end, miles: $0.miles * scale) }
            }
        }
        return spans
    }

    /// Elapsed time between two instants minus any overlap with pause intervals.
    static func movingTime(from start: Date, to end: Date, paused: [DateInterval]) -> TimeInterval {
        guard end > start else { return 0 }
        let window = DateInterval(start: start, end: end)
        let pausedTime = paused.reduce(0.0) { total, pause in
            guard let overlap = window.intersection(with: pause) else { return total }
            return total + overlap.duration
        }
        return max(window.duration - pausedTime, 0)
    }

    static func averageHeartRate(_ points: [(date: Date, bpm: Double)], from start: Date, to end: Date) -> Double? {
        let inRange = points.filter { $0.date >= start && $0.date <= end }.map(\.bpm)
        guard !inRange.isEmpty else { return nil }
        return inRange.reduce(0, +) / Double(inRange.count)
    }
}
