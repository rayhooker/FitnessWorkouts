//
//  CalendarModels.swift
//  FitnessWorkouts (iPhone / iPad)
//
//  Workout calendar: every workout type in Health, colored by category like Garmin Connect.
//

import HealthKit
import SwiftUI

enum WorkoutCategory: String, CaseIterable, Identifiable, Hashable, Sendable {
    case run, walk, cycle, swim, strength, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .run: "Running"
        case .walk: "Walking & Hiking"
        case .cycle: "Cycling"
        case .swim: "Swimming"
        case .strength: "Strength & Classes"
        case .other: "Other"
        }
    }

    var color: Color {
        switch self {
        case .run: .orange
        case .walk: .green
        case .cycle: .blue
        case .swim: .cyan
        case .strength: .purple
        case .other: .gray
        }
    }

    var systemImage: String {
        switch self {
        case .run: "figure.run"
        case .walk: "figure.walk"
        case .cycle: "figure.outdoor.cycle"
        case .swim: "figure.pool.swim"
        case .strength: "figure.strengthtraining.traditional"
        case .other: "figure.mixed.cardio"
        }
    }

    /// Pace (min/mi) for on-foot workouts, speed (mph) for the rest.
    var usesPace: Bool { self == .run || self == .walk }

    init(activityType: HKWorkoutActivityType) {
        switch activityType {
        case .running: self = .run
        case .walking, .hiking: self = .walk
        case .cycling, .handCycling: self = .cycle
        case .swimming, .waterFitness: self = .swim
        case .traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining,
             .highIntensityIntervalTraining, .yoga, .pilates, .crossTraining, .flexibility,
             .mixedCardio, .cardioDance, .barre:
            self = .strength
        default: self = .other
        }
    }
}

struct CalendarWorkout: Identifiable, Hashable, Sendable {
    let id: UUID
    let start: Date
    let end: Date
    let duration: TimeInterval
    let category: WorkoutCategory
    /// Our name for the activity: "Run", "Treadmill Run", "Walk"…
    let activityTitle: String
    /// The workout's own name from Health, when it has one (shown in Apple Fitness).
    let workoutName: String?
    let distanceMiles: Double?
    let activeKilocalories: Double?
    let averageHeartRate: Double?
    let isIndoor: Bool
    let sourceName: String

    /// "Run - Easy Run", or just "Run" when the workout has no name of its own.
    var title: String {
        guard let workoutName,
              workoutName.caseInsensitiveCompare(activityTitle) != .orderedSame else { return activityTitle }
        return "\(activityTitle) - \(workoutName)"
    }

    var paceSecondsPerMile: TimeInterval? {
        guard let distanceMiles, distanceMiles > 0.01, duration > 0 else { return nil }
        return duration / distanceMiles
    }

    var speedMph: Double? {
        guard let distanceMiles, distanceMiles > 0.01, duration > 0 else { return nil }
        return distanceMiles / (duration / 3600)
    }

    /// "3.82 mi 0:47:36" (Garmin-style), or just the time when there is no distance.
    var summaryLine: String {
        if let distanceMiles, distanceMiles > 0.01 {
            return "\(Fmt.miles(distanceMiles, digits: 2)) mi \(Fmt.duration(duration))"
        }
        return Fmt.duration(duration)
    }

    /// Short line for narrower layouts: "3.8 mi" or "45:10".
    var shortSummary: String {
        if let distanceMiles, distanceMiles > 0.01 { return "\(Fmt.miles(distanceMiles)) mi" }
        return Fmt.duration(duration)
    }

    static func name(for type: HKWorkoutActivityType, indoor: Bool) -> String {
        switch type {
        case .running: indoor ? "Treadmill Run" : "Run"
        case .walking: indoor ? "Indoor Walk" : "Walk"
        case .hiking: "Hike"
        case .cycling: indoor ? "Indoor Ride" : "Ride"
        case .handCycling: "Hand Cycling"
        case .swimming: "Swim"
        case .waterFitness: "Water Fitness"
        case .traditionalStrengthTraining, .functionalStrengthTraining: "Strength"
        case .coreTraining: "Core"
        case .highIntensityIntervalTraining: "HIIT"
        case .yoga: "Yoga"
        case .pilates: "Pilates"
        case .crossTraining: "Cross Training"
        case .flexibility: "Flexibility"
        case .mixedCardio: "Mixed Cardio"
        case .cardioDance: "Dance"
        case .barre: "Barre"
        case .elliptical: "Elliptical"
        case .rowing: "Rowing"
        case .stairClimbing, .stairs: "Stairs"
        case .tennis: "Tennis"
        case .pickleball: "Pickleball"
        case .golf: "Golf"
        case .soccer: "Soccer"
        case .basketball: "Basketball"
        case .cooldown: "Cooldown"
        default: "Workout"
        }
    }
}

/// Distance, time and calories for a set of workouts (a week or a month).
struct WorkoutTotals: Sendable {
    var miles: Double = 0
    var duration: TimeInterval = 0
    var kilocalories: Double = 0
    var count = 0

    init(_ workouts: [CalendarWorkout] = []) {
        for workout in workouts {
            miles += workout.distanceMiles ?? 0
            duration += workout.duration
            kilocalories += workout.activeKilocalories ?? 0
            count += 1
        }
    }
}

struct SplitResult: Sendable {
    enum Source: Sendable {
        /// Distance readings recorded during the workout (Apple Watch).
        case distanceSamples
        /// Calculated from the GPS route the recording app saved.
        case route
        /// The distance was saved as one total or at a constant speed, so splits would be identical.
        case evenlySpread
        /// No distance readings or route.
        case unavailable
        /// Not a distance workout.
        case notApplicable
    }

    let splits: [WorkoutSplit]
    let source: Source
}

struct HeartRatePoint: Identifiable, Sendable {
    let id = UUID()
    let date: Date
    let bpm: Double
}
