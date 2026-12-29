//
//  ReadinessCalculator.swift
//  Pure readiness math, separated from HealthKit so it can be unit-tested.
//
//  Method (HRV4Training / Plews style, adapted to Apple Watch SDNN):
//   1. Each night's HRV = mean of ln(SDNN) for readings taken while asleep.
//   2. Baseline = mean (μ) and SD (σ) of nightly ln(SDNN) over the last 60 days.
//   3. Current trend = mean ln(SDNN) of the last 7 days (including last night).
//   4. HRV z = (7-day mean − μ) / σ.
//   5. Resting heart rate z is computed the same way but inverted (lower RHR = better),
//      and blended: z = 0.6 × HRV z + 0.4 × RHR z (HRV only if RHR is unavailable).
//   6. Score = 75 + 15 × z, clamped to 0…100. Status bands at z = +0.5, −0.5, −1.0.
//

import Foundation

nonisolated enum ReadinessCalculator {
    static let baselineDays = 60
    static let trendDays = 7
    static let minimumBaselineNights = 14
    static let minimumTrendNights = 3
    static let hrvWeight = 0.6
    static let restingHRWeight = 0.4
    /// Floors on σ so a very stable baseline doesn't turn tiny changes into huge z-scores.
    static let minimumLnHRVSD = 0.05
    static let minimumRestingHRSD = 1.0

    static func compute(nights: [NightlyRecovery],
                        now: Date = .now,
                        calendar: Calendar = .current) -> ReadinessResult {
        let today = calendar.startOfDay(for: now)
        let baselineStart = calendar.date(byAdding: .day, value: -(baselineDays - 1), to: today) ?? today
        let trendStart = calendar.date(byAdding: .day, value: -(trendDays - 1), to: today) ?? today

        let sorted = nights
            .filter { $0.night >= baselineStart && $0.night <= today }
            .sorted { $0.night < $1.night }
        let week = sorted.filter { $0.night >= trendStart }
        let lastNight = sorted.last.flatMap { calendar.isDate($0.night, inSameDayAs: today) ? $0 : nil }

        let chartStart = calendar.date(byAdding: .day, value: -29, to: today) ?? today
        var result = ReadinessResult(
            day: today,
            computedAt: now,
            lastNightHRV: lastNight?.hrvMilliseconds,
            lastRestingHR: lastNight?.restingHeartRate,
            baselineNights: sorted.count,
            weekNights: week.count,
            requiredBaselineNights: minimumBaselineNights,
            unusuallyHighHRV: false,
            recentNights: sorted.filter { $0.night >= chartStart }
        )

        // HRV baseline and band.
        let lnValues = sorted.map(\.lnHRV)
        if let mu = mean(lnValues) {
            let sigma = max(standardDeviation(lnValues) ?? 0, minimumLnHRVSD)
            result.baselineHRV = exp(mu)
            result.normalHRVLow = exp(mu - 0.5 * sigma)
            result.normalHRVHigh = exp(mu + 0.5 * sigma)
            if let weekMean = mean(week.map(\.lnHRV)) {
                result.weekHRV = exp(weekMean)
                if sorted.count >= minimumBaselineNights, week.count >= minimumTrendNights {
                    result.hrvZ = (weekMean - mu) / sigma
                }
            }
        }

        // Resting heart rate (inverted).
        let rhrBaseline = sorted.compactMap(\.restingHeartRate)
        let rhrWeek = week.compactMap(\.restingHeartRate)
        if let muR = mean(rhrBaseline) {
            result.baselineRestingHR = muR
            if let weekR = mean(rhrWeek) {
                result.weekRestingHR = weekR
                if rhrBaseline.count >= minimumBaselineNights, rhrWeek.count >= minimumTrendNights {
                    let sigmaR = max(standardDeviation(rhrBaseline) ?? 0, minimumRestingHRSD)
                    result.restingHRZ = (muR - weekR) / sigmaR
                }
            }
        }

        guard let hrvZ = result.hrvZ else { return result }   // still calibrating

        let z = result.restingHRZ.map { hrvWeight * hrvZ + restingHRWeight * $0 } ?? hrvZ
        result.zScore = z
        result.score = min(max(Int((75 + 15 * z).rounded()), 0), 100)
        result.status = ReadinessStatus(z: z)
        result.unusuallyHighHRV = hrvZ > 1.5
        return result
    }

    // MARK: - Grouping raw readings into nights

    /// The night an instant belongs to: the calendar day you woke up on. Readings from noon
    /// onward count toward the next morning, so 11 pm and 5 am land on the same night.
    static func nightKey(for date: Date, calendar: Calendar = .current) -> Date {
        let shifted = calendar.date(byAdding: .hour, value: 12, to: date) ?? date
        return calendar.startOfDay(for: shifted)
    }

    /// Builds nightly values from HRV readings (time, SDNN ms) that were already filtered to
    /// sleep periods, plus daily resting heart rates keyed by start of day.
    static func nights(fromSleepHRV readings: [(date: Date, sdnn: Double)],
                       restingHeartRates: [Date: Double],
                       calendar: Calendar = .current) -> [NightlyRecovery] {
        var grouped: [Date: [Double]] = [:]
        for reading in readings where reading.sdnn > 0 {
            grouped[nightKey(for: reading.date, calendar: calendar), default: []].append(log(reading.sdnn))
        }
        return grouped.compactMap { night, lnValues in
            guard let lnMean = mean(lnValues) else { return nil }
            return NightlyRecovery(night: night,
                                   lnHRV: lnMean,
                                   hrvSampleCount: lnValues.count,
                                   restingHeartRate: restingHeartRates[night])
        }
        .sorted { $0.night < $1.night }
    }

    // MARK: - Statistics

    static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    /// Sample standard deviation (n − 1).
    static func standardDeviation(_ values: [Double]) -> Double? {
        guard values.count >= 2, let m = mean(values) else { return nil }
        let variance = values.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(values.count - 1)
        return variance.squareRoot()
    }
}
