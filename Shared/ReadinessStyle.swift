//
//  ReadinessStyle.swift
//  Colors and formatting for readiness, shared by the iPhone app, watch app and widget.
//

import SwiftUI

extension ReadinessStatus {
    var color: Color {
        switch self {
        case .primed: .green
        case .balanced: .teal
        case .strained: .orange
        case .low: .red
        }
    }

    var systemImage: String {
        switch self {
        case .primed: "bolt.heart.fill"
        case .balanced: "heart.fill"
        case .strained: "exclamationmark.heart.fill"
        case .low: "bed.double.fill"
        }
    }
}

extension ReadinessResult {
    /// "78" or "--" while calibrating.
    var scoreText: String { score.map(String.init) ?? "--" }

    /// 0…1 for gauges.
    var gaugeValue: Double { Double(score ?? 0) / 100 }

    var statusTitle: String {
        status?.title ?? "Calibrating"
    }

    var statusColor: Color { status?.color ?? .gray }

    /// "9 of 14 nights" while the baseline is being built.
    var calibrationText: String {
        if baselineNights < requiredBaselineNights {
            return "Baseline: \(baselineNights) of \(requiredBaselineNights) nights"
        }
        return "Need \(ReadinessCalculator.minimumTrendNights) nights this week (have \(weekNights))"
    }

    static func ms(_ value: Double?) -> String {
        value.map { "\(Int($0.rounded())) ms" } ?? "--"
    }

    static func bpm(_ value: Double?) -> String {
        value.map { "\(Int($0.rounded())) bpm" } ?? "--"
    }
}
