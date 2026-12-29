//
//  WorkoutCalendarService.swift
//  FitnessWorkouts (iPhone / iPad)
//
//  Reads all workouts in a date range from Health for the calendar.
//

import CoreLocation
import Foundation
import HealthKit

struct WorkoutCalendarService {
    private static let store = HKHealthStore()

    private static let distanceIdentifiers: [HKQuantityTypeIdentifier] = [
        .distanceWalkingRunning, .distanceCycling, .distanceSwimming, .distanceWheelchair,
    ]
    private static let energyType = HKQuantityType(.activeEnergyBurned)
    private static let heartRateType = HKQuantityType(.heartRate)
    private static let bpm = HKUnit.count().unitDivided(by: .minute())

    static var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = [HKObjectType.workoutType(), energyType, heartRateType,
                                        HKSeriesType.workoutRoute()]
        for identifier in distanceIdentifiers { types.insert(HKQuantityType(identifier)) }
        return types
    }

    func requestAuthorization() async throws {
        try await Self.store.requestAuthorization(toShare: [], read: Self.readTypes)
    }

    /// Every workout that started in `[start, end)`, oldest first.
    func fetchWorkouts(from start: Date, to end: Date) async throws -> [CalendarWorkout] {
        let range = HKQuery.predicateForSamples(withStart: start, end: end, options: [.strictStartDate])
        let workouts = try await HKSampleQueryDescriptor(
            predicates: [.workout(range)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        ).result(for: Self.store)

        var results: [CalendarWorkout] = []
        results.reserveCapacity(workouts.count)
        for workout in workouts {
            results.append(await calendarWorkout(from: workout))
        }
        return results
    }

    /// One workout by its Health ID (used when opening a run from the Summary tab).
    func fetchWorkout(id: UUID) async -> CalendarWorkout? {
        guard let workout = try? await HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForObject(with: id))],
            sortDescriptors: []
        ).result(for: Self.store).first else { return nil }
        return await calendarWorkout(from: workout)
    }

    private func calendarWorkout(from workout: HKWorkout) async -> CalendarWorkout {
        var distance = Self.distanceMiles(workout)
        // Some apps don't attach a distance total to the workout; sum the samples instead.
        if distance == nil, workout.workoutActivityType == .running || workout.workoutActivityType == .walking {
            distance = await sampledWalkingRunningMiles(during: workout)
        }
        return Self.makeCalendarWorkout(workout, distance: distance)
    }

    func heartRateSamples(for workout: CalendarWorkout) async -> [HeartRatePoint] {
        let range = HKQuery.predicateForSamples(withStart: workout.start, end: workout.end, options: [])
        let samples = (try? await HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: Self.heartRateType, predicate: range)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        ).result(for: Self.store)) ?? []
        let points = samples.map { HeartRatePoint(date: $0.startDate, bpm: $0.quantity.doubleValue(for: Self.bpm)) }
        // Keep charts light: at most ~300 points.
        let step = max(points.count / 300, 1)
        return stride(from: 0, to: points.count, by: step).map { points[$0] }
    }

    // MARK: - Mapping

    private static func distanceMiles(_ workout: HKWorkout) -> Double? {
        for identifier in distanceIdentifiers {
            if let miles = workout.statistics(for: HKQuantityType(identifier))?
                .sumQuantity()?.doubleValue(for: .mile()), miles > 0 {
                return miles
            }
        }
        if let miles = workout.totalDistance?.doubleValue(for: .mile()), miles > 0 { return miles }
        return nil
    }

    private func sampledWalkingRunningMiles(during workout: HKWorkout) async -> Double? {
        let range = HKQuery.predicateForSamples(withStart: workout.startDate, end: workout.endDate,
                                                options: [.strictStartDate])
        let query = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.distanceWalkingRunning), predicate: range),
            options: .cumulativeSum
        )
        guard let miles = (try? await query.result(for: Self.store))?
            .sumQuantity()?.doubleValue(for: .mile()), miles > 0 else { return nil }
        return miles
    }

    private static func makeCalendarWorkout(_ workout: HKWorkout, distance: Double?) -> CalendarWorkout {
        let indoor = (workout.metadata?[HKMetadataKeyIndoorWorkout] as? Bool) ?? false
        let energy = workout.statistics(for: energyType)?.sumQuantity()?.doubleValue(for: .kilocalorie())
            ?? workout.totalEnergyBurned?.doubleValue(for: .kilocalorie())
        let heartRate = workout.statistics(for: heartRateType)?.averageQuantity()?.doubleValue(for: bpm)

        return CalendarWorkout(
            id: workout.uuid,
            start: workout.startDate,
            end: workout.endDate,
            duration: workout.duration,
            category: WorkoutCategory(activityType: workout.workoutActivityType),
            activityTitle: CalendarWorkout.name(for: workout.workoutActivityType, indoor: indoor),
            workoutName: workoutName(from: workout.metadata),
            distanceMiles: distance,
            activeKilocalories: energy,
            averageHeartRate: heartRate,
            isIndoor: indoor,
            sourceName: workout.sourceRevision.source.name
        )
    }

    /// The workout's own name. HealthKit's documented key is the brand name (used by apps for
    /// named workouts); other apps may store a name under their own "…name" / "…title" key.
    static func workoutName(from metadata: [String: Any]?) -> String? {
        guard let metadata else { return nil }
        func clean(_ value: Any?) -> String? {
            guard let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty else { return nil }
            return text
        }
        if let brand = clean(metadata[HKMetadataKeyWorkoutBrandName]) { return brand }

        let notNames: Set<String> = [
            HKMetadataKeyTimeZone, HKMetadataKeyExternalUUID, HKMetadataKeySyncIdentifier,
            HKMetadataKeyDeviceName, HKMetadataKeyDeviceManufacturerName, HKMetadataKeyDeviceSerialNumber,
            HKMetadataKeyAppleFitnessPlusCatalogIdentifier,
        ]
        for key in metadata.keys.sorted() where !notNames.contains(key) {
            let lowered = key.lowercased()
            guard lowered.contains("name") || lowered.contains("title"),
                  !lowered.contains("device"), !lowered.contains("manufacturer") else { continue }
            if let name = clean(metadata[key]) { return name }
        }
        return nil
    }

    // MARK: - Splits

    /// Per-mile splits for runs, walks and rides. Uses the workout's distance samples when they
    /// carry real pace detail (Apple Watch records them every few seconds); otherwise the GPS route,
    /// if the recording app saved one; otherwise reports that splits aren't available.
    func splits(for workout: CalendarWorkout, heartRates: [HeartRatePoint]) async -> SplitResult {
        let distanceType: HKQuantityType
        switch workout.category {
        case .run, .walk: distanceType = HKQuantityType(.distanceWalkingRunning)
        case .cycle: distanceType = HKQuantityType(.distanceCycling)
        default: return SplitResult(splits: [], source: .notApplicable)
        }

        guard let hkWorkout = try? await HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForObject(with: workout.id))],
            sortDescriptors: []
        ).result(for: Self.store).first else { return SplitResult(splits: [], source: .unavailable) }

        let paused = Self.pauseIntervals(hkWorkout)
        let hr = heartRates.map { (date: $0.date, bpm: $0.bpm) }

        // 1. Distance samples.
        let samples = await distanceSpans(for: hkWorkout, type: distanceType)
        if SplitCalculator.hasPaceDetail(samples) {
            let result = SplitCalculator.splits(samples: samples, paused: paused, heartRates: hr)
            if !result.isEmpty { return SplitResult(splits: result, source: .distanceSamples) }
        }

        // 2. GPS route.
        let route = await routeSpans(for: hkWorkout, workoutMiles: workout.distanceMiles)
        if SplitCalculator.hasPaceDetail(route) {
            let result = SplitCalculator.splits(samples: route, paused: paused, heartRates: hr)
            if !result.isEmpty { return SplitResult(splits: result, source: .route) }
        }

        return SplitResult(splits: [], source: samples.isEmpty ? .unavailable : .evenlySpread)
    }

    private func distanceSpans(for workout: HKWorkout, type: HKQuantityType) async -> [DistanceSampleSpan] {
        // Samples linked to the workout; otherwise samples from the same app during the workout
        // (filtering by source avoids double-counting the iPhone's own step distance).
        var samples = (try? await HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type, predicate: HKQuery.predicateForObjects(from: workout))],
            sortDescriptors: [SortDescriptor(\.startDate)]
        ).result(for: Self.store)) ?? []
        if samples.isEmpty {
            let range = HKQuery.predicateForSamples(withStart: workout.startDate, end: workout.endDate,
                                                    options: [.strictStartDate])
            let bundle = workout.sourceRevision.source.bundleIdentifier
            samples = ((try? await HKSampleQueryDescriptor(
                predicates: [.quantitySample(type: type, predicate: range)],
                sortDescriptors: [SortDescriptor(\.startDate)]
            ).result(for: Self.store)) ?? [])
                .filter { $0.sourceRevision.source.bundleIdentifier == bundle }
        }
        return samples.map {
            DistanceSampleSpan(start: $0.startDate, end: $0.endDate, miles: $0.quantity.doubleValue(for: .mile()))
        }
    }

    private func routeSpans(for workout: HKWorkout, workoutMiles: Double?) async -> [DistanceSampleSpan] {
        guard let routes = try? await HKSampleQueryDescriptor(
            predicates: [.workoutRoute(HKQuery.predicateForObjects(from: workout))],
            sortDescriptors: [SortDescriptor(\.startDate)]
        ).result(for: Self.store), !routes.isEmpty else { return [] }

        var locations: [CLLocation] = []
        for route in routes {
            do {
                for try await location in HKWorkoutRouteQueryDescriptor(route).results(for: Self.store) {
                    locations.append(location)
                }
            } catch {
                continue
            }
        }
        // Drop fixes with poor accuracy, then measure the distance between consecutive points.
        let good = locations
            .filter { $0.horizontalAccuracy >= 0 && $0.horizontalAccuracy <= 50 }
            .sorted { $0.timestamp < $1.timestamp }
        guard good.count >= 2 else { return [] }
        var points: [(date: Date, metersFromPrevious: Double)] = [(good[0].timestamp, 0)]
        for i in 1..<good.count {
            points.append((good[i].timestamp, good[i].distance(from: good[i - 1])))
        }
        return SplitCalculator.spans(fromRoute: points, workoutMiles: workoutMiles)
    }

    /// Pause → resume (manual or automatic) periods, which don't count toward split times.
    private static func pauseIntervals(_ workout: HKWorkout) -> [DateInterval] {
        let events = (workout.workoutEvents ?? []).sorted { $0.dateInterval.start < $1.dateInterval.start }
        var intervals: [DateInterval] = []
        var pausedAt: Date?
        for event in events {
            switch event.type {
            case .pause, .motionPaused:
                if pausedAt == nil { pausedAt = event.dateInterval.start }
            case .resume, .motionResumed:
                if let start = pausedAt, event.dateInterval.start > start {
                    intervals.append(DateInterval(start: start, end: event.dateInterval.start))
                }
                pausedAt = nil
            default:
                break
            }
        }
        if let start = pausedAt, workout.endDate > start {
            intervals.append(DateInterval(start: start, end: workout.endDate))
        }
        return intervals
    }
}
