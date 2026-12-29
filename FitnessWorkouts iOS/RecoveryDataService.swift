//
//  RecoveryDataService.swift
//  FitnessWorkouts (iPhone)
//
//  Reads overnight HRV (SDNN), sleep and resting heart rate from Health on the iPhone, which keeps
//  the full history needed for a 60-day baseline. (The watch only keeps about a week.)
//

import Foundation
import HealthKit

struct RecoveryDataService {
    private static let sharedStore = HKHealthStore()
    private let store: HKHealthStore

    init(store: HKHealthStore? = nil) {
        self.store = store ?? Self.sharedStore
    }

    static let hrvType = HKQuantityType(.heartRateVariabilitySDNN)
    static let restingHRType = HKQuantityType(.restingHeartRate)
    static let sleepType = HKCategoryType(.sleepAnalysis)

    static var readTypes: Set<HKObjectType> { [hrvType, restingHRType, sleepType] }

    func requestAuthorization() async throws {
        try await store.requestAuthorization(toShare: [], read: Self.readTypes)
    }

    /// Nightly recovery values for the baseline window (plus one extra day of margin).
    func fetchNights(now: Date = .now, calendar: Calendar = .current) async throws -> [NightlyRecovery] {
        let days = ReadinessCalculator.baselineDays + 1
        let start = calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: now)) ?? now
        let range = HKQuery.predicateForSamples(withStart: start, end: now, options: [])

        // Sleep periods (any "asleep" stage: core, deep, REM or unspecified).
        let sleepSamples = try await HKSampleQueryDescriptor(
            predicates: [.categorySample(type: Self.sleepType, predicate: range)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        ).result(for: store)
        let asleepValues = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        let asleep = sleepSamples
            .filter { asleepValues.contains($0.value) }
            .map { DateInterval(start: $0.startDate, end: max($0.endDate, $0.startDate)) }
        let nightsWithSleepData = Set(asleep.map { ReadinessCalculator.nightKey(for: $0.end, calendar: calendar) })

        // HRV readings: keep those taken while asleep. On a night with no sleep data at all
        // (watch not worn to bed with Sleep set up), fall back to readings between midnight and 7 am.
        let hrvSamples = try await HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: Self.hrvType, predicate: range)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        ).result(for: store)
        let ms = HKUnit.secondUnit(with: .milli)
        var readings: [(date: Date, sdnn: Double)] = []
        for sample in hrvSamples {
            let time = sample.startDate
            let night = ReadinessCalculator.nightKey(for: time, calendar: calendar)
            let duringSleep = asleep.contains { $0.contains(time) }
            let fallback = !nightsWithSleepData.contains(night) && calendar.component(.hour, from: time) < 7
            if duringSleep || fallback {
                readings.append((time, sample.quantity.doubleValue(for: ms)))
            }
        }

        // Resting heart rate: Apple records about one value per day.
        let rhrSamples = try await HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: Self.restingHRType, predicate: range)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        ).result(for: store)
        let bpm = HKUnit.count().unitDivided(by: .minute())
        var rhrByDay: [Date: [Double]] = [:]
        for sample in rhrSamples {
            rhrByDay[calendar.startOfDay(for: sample.startDate), default: []]
                .append(sample.quantity.doubleValue(for: bpm))
        }
        let restingHeartRates = rhrByDay.compactMapValues { ReadinessCalculator.mean($0) }

        return ReadinessCalculator.nights(fromSleepHRV: readings,
                                          restingHeartRates: restingHeartRates,
                                          calendar: calendar)
    }
}
