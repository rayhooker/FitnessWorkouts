//
//  ReadinessModels.swift
//  Shared by the iPhone app (which calculates readiness), the watch app and the widget.
//

import Foundation

/// One night of recovery data.
nonisolated struct NightlyRecovery: Codable, Hashable, Identifiable, Sendable {
    /// Start of the calendar day you woke up on.
    var night: Date
    /// Mean of ln(SDNN) across the HRV readings taken while asleep.
    var lnHRV: Double
    var hrvSampleCount: Int
    /// Resting heart rate for that day (bpm), if Health has one.
    var restingHeartRate: Double?

    var id: Date { night }
    /// Geometric-mean SDNN in milliseconds, for display.
    var hrvMilliseconds: Double { exp(lnHRV) }
}

nonisolated enum ReadinessStatus: String, Codable, Sendable, CaseIterable {
    case primed, balanced, strained, low

    var title: String {
        switch self {
        case .primed: "Primed"
        case .balanced: "Balanced"
        case .strained: "Strained"
        case .low: "Low"
        }
    }

    var guidance: String {
        switch self {
        case .primed: "Recovered above your normal. A good day for intervals or a hard effort."
        case .balanced: "Within your normal range. Train as planned."
        case .strained: "A little below normal. Consider easier miles or Zone 2 today."
        case .low: "Well below normal. Prioritize rest, sleep and hydration."
        }
    }

    init(z: Double) {
        switch z {
        case 0.5...: self = .primed
        case -0.5..<0.5: self = .balanced
        case -1.0 ..< -0.5: self = .strained
        default: self = .low
        }
    }
}

nonisolated struct ReadinessResult: Codable, Hashable, Sendable {
    /// The day this result is for (the day you woke up).
    var day: Date
    var computedAt: Date

    /// 0–100, or nil while the baseline is still being built.
    var score: Int?
    var status: ReadinessStatus?
    /// Combined z-score (HRV and resting heart rate).
    var zScore: Double?
    var hrvZ: Double?
    var restingHRZ: Double?

    /// Last night's HRV (ms), if there was a reading.
    var lastNightHRV: Double?
    /// 7-day average HRV (geometric mean, ms).
    var weekHRV: Double?
    /// Baseline HRV (geometric mean, ms) and the normal band (baseline ± 0.5 SD in log space).
    var baselineHRV: Double?
    var normalHRVLow: Double?
    var normalHRVHigh: Double?

    var lastRestingHR: Double?
    var weekRestingHR: Double?
    var baselineRestingHR: Double?

    var baselineNights: Int
    var weekNights: Int
    var requiredBaselineNights: Int

    /// HRV far above baseline can mean acute overreaching rather than great recovery.
    var unusuallyHighHRV: Bool

    /// The last 30 nights, oldest first, for charts.
    var recentNights: [NightlyRecovery]

    var isCalibrating: Bool { score == nil }

    /// A result is shown as current only for the day it was calculated for (or the day after,
    /// before last night's data has synced).
    func isCurrent(now: Date = .now, calendar: Calendar = .current) -> Bool {
        let today = calendar.startOfDay(for: now)
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today) else { return false }
        return day >= yesterday
    }
}
