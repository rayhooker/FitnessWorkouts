//
//  FitnessWorkouts_Watch_AppTests.swift
//  FitnessWorkouts Watch AppTests
//
//  Created by Ray Hooker on 11/21/26.
//

import Foundation
import Testing
@testable import FitnessWorkouts_Watch_App

struct MileageCalculatorTests {
    /// Fixed Sunday-first Gregorian calendar so results don't depend on the test machine's locale.
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        cal.firstWeekday = 1
        return cal
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 7) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    private func run(_ start: Date, miles: Double, minutes: Double = 30) -> RunSummary {
        RunSummary(id: UUID(), startDate: start, endDate: start.addingTimeInterval(minutes * 60),
                   duration: minutes * 60, distanceMiles: miles)
    }

    // Saturday Nov 21 2026; week runs Sun Nov 15 – Sat Nov 21.
    private var now: Date { date(2026, 11, 21, 12) }

    @Test func totalsOnlyCurrentWeek() {
        let runs = [
            run(date(2026, 11, 14), miles: 10),   // last Saturday – previous week
            run(date(2026, 11, 15), miles: 3),    // Sunday – this week
            run(date(2026, 11, 18), miles: 4.5),
            run(date(2026, 11, 21), miles: 2.5),
        ]
        let snap = MileageCalculator.snapshot(from: runs, goal: 20, now: now, calendar: calendar)

        #expect(snap.totalMiles == 10)
        #expect(snap.runCount == 3)
        #expect(snap.previousWeekMiles == 10)
        #expect(snap.goalProgress == 0.5)
        #expect(snap.remainingMiles == 10)
    }

    @Test func buildsSevenDaysAndEightWeeks() {
        let snap = MileageCalculator.snapshot(from: [], goal: 20, now: now, calendar: calendar)
        #expect(snap.days.count == 7)
        #expect(snap.weeks.count == 8)
        #expect(snap.weeks.last?.weekStart == snap.weekStart)
        #expect(calendar.component(.weekday, from: snap.weekStart) == 1)
    }

    @Test func dailyBucketsByStartDay() {
        let runs = [
            run(date(2026, 11, 18, 6), miles: 2),
            run(date(2026, 11, 18, 18), miles: 3),
        ]
        let snap = MileageCalculator.snapshot(from: runs, goal: 20, now: now, calendar: calendar)
        // Wednesday is index 3 for a Sunday-first week.
        #expect(snap.days[3].miles == 5)
        #expect(snap.days.filter { $0.miles > 0 }.count == 1)
    }

    @Test func progressCapsAtOne() {
        let snap = MileageCalculator.snapshot(from: [run(date(2026, 11, 16), miles: 30)],
                                              goal: 20, now: now, calendar: calendar)
        #expect(snap.goalProgress == 1)
        #expect(snap.remainingMiles == 0)
    }

    @Test func paceAndFormatting() {
        let r = run(date(2026, 11, 16), miles: 3, minutes: 27)   // 9:00 /mi
        #expect(Fmt.pace(r.paceSecondsPerMile) == "9:00")
        #expect(Fmt.duration(3_932) == "1:05:32")
        #expect(Fmt.duration(1_620) == "27:00")
    }

    @Test func mergeKeepsDistinctRunsFromEverySource() {
        // Phone history: 5 runs in the week of Nov 8, three of them indoor / from other apps.
        let phone = [
            run(date(2026, 11, 8), miles: 3.1),
            run(date(2026, 11, 9), miles: 4.0),
            run(date(2026, 11, 10), miles: 5.0),
            run(date(2026, 11, 12), miles: 3.0),
            run(date(2026, 11, 14), miles: 8.0),
        ]
        // Watch only has the latest run, and without its distance.
        var watchCopy = phone[4]
        watchCopy.distanceMiles = 0
        let merged = MileageCalculator.merge(phone, [watchCopy])

        #expect(merged.count == 5)
        #expect(merged.first?.distanceMiles == 8.0)
        let snap = MileageCalculator.snapshot(from: merged, goal: 20, now: now, calendar: calendar)
        #expect(abs((snap.previousWeekMiles ?? 0) - 23.1) < 0.001)
        #expect(snap.weeks[snap.weeks.count - 2].runCount == 5)
    }

    @Test func mergeCollapsesSameWorkoutWithDifferentIDs() {
        let a = run(date(2026, 11, 16), miles: 0)
        var b = a
        b.id = UUID()
        b.distanceMiles = 4.2
        let merged = MileageCalculator.merge([a], [b])
        #expect(merged.count == 1)
        #expect(merged.first?.distanceMiles == 4.2)
    }

    @Test func payloadRoundTrips() {
        let runs = [run(date(2026, 11, 16), miles: 4.2)]
        let decoded = RunPayload.decode(RunPayload.encode(runs))
        #expect(decoded?.runs == runs)
    }

    @Test func windowStartCoversEightWeeks() {
        let start = MileageCalculator.windowStart(now: now, calendar: calendar, weekCount: 8)
        #expect(start == date(2026, 9, 27, 0))
    }
}

struct ReadinessCalculatorTests {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        return cal
    }

    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 9))!
    }

    private func night(_ daysBack: Int, hrv: Double, rhr: Double? = nil) -> NightlyRecovery {
        let today = calendar.startOfDay(for: now)
        return NightlyRecovery(night: calendar.date(byAdding: .day, value: -daysBack, to: today)!,
                               lnHRV: log(hrv), hrvSampleCount: 3, restingHeartRate: rhr)
    }

    /// 60 nights alternating 10% above / below `center`.
    private func steadyNights(center: Double = 50, rhr: Double? = nil) -> [NightlyRecovery] {
        (0..<60).map { night($0, hrv: center * ($0.isMultiple(of: 2) ? 1.1 : 0.9), rhr: rhr) }
    }

    @Test func calibratesUntilFourteenNights() {
        let nights = (0..<10).map { night($0, hrv: 50) }
        let r = ReadinessCalculator.compute(nights: nights, now: now, calendar: calendar)
        #expect(r.score == nil)
        #expect(r.isCalibrating)
        #expect(r.baselineNights == 10)
    }

    @Test func normalWeekScoresBalanced() {
        let r = ReadinessCalculator.compute(nights: steadyNights(), now: now, calendar: calendar)
        #expect(r.status == .balanced)
        #expect((70...80).contains(r.score ?? -1))
    }

    @Test func depressedWeekScoresLow() {
        var nights = steadyNights().filter { $0.night < calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now))! }
        nights += (0..<7).map { night($0, hrv: 40) }
        let r = ReadinessCalculator.compute(nights: nights, now: now, calendar: calendar)
        #expect(r.status == .low)
        #expect((r.score ?? 100) < 60)
    }

    @Test func elevatedWeekScoresPrimed() {
        var nights = steadyNights().filter { $0.night < calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now))! }
        nights += (0..<7).map { night($0, hrv: 58) }
        let r = ReadinessCalculator.compute(nights: nights, now: now, calendar: calendar)
        #expect(r.status == .primed)
        #expect((r.score ?? 0) >= 83)
    }

    @Test func higherRestingHeartRateLowersScore() {
        let cutoff = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now))!
        var nights = steadyNights().filter { $0.night < cutoff }.enumerated().map { i, n in
            var copy = n
            copy.restingHeartRate = i.isMultiple(of: 2) ? 51 : 53
            return copy
        }
        nights += (0..<7).map { night($0, hrv: $0.isMultiple(of: 2) ? 55 : 45, rhr: 58) }
        let r = ReadinessCalculator.compute(nights: nights, now: now, calendar: calendar)
        #expect((r.restingHRZ ?? 0) < 0)
        #expect((r.zScore ?? 0) < (r.hrvZ ?? 0))
    }

    @Test func scoreIsClampedTo100() {
        var nights = steadyNights().filter { $0.night < calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now))! }
        nights += (0..<7).map { night($0, hrv: 150) }
        let r = ReadinessCalculator.compute(nights: nights, now: now, calendar: calendar)
        #expect(r.score == 100)
        #expect(r.unusuallyHighHRV)
    }

    @Test func eveningAndEarlyMorningShareANight() {
        let evening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 23))!
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 5))!
        let afternoon = calendar.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 13))!
        let dec29 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 29))!
        #expect(ReadinessCalculator.nightKey(for: evening, calendar: calendar) == dec29)
        #expect(ReadinessCalculator.nightKey(for: morning, calendar: calendar) == dec29)
        #expect(ReadinessCalculator.nightKey(for: afternoon, calendar: calendar) != dec29)
    }

    @Test func nightlyValueIsGeometricMean() {
        let t1 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 2))!
        let t2 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 4))!
        let dec29 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 29))!
        let nights = ReadinessCalculator.nights(fromSleepHRV: [(t1, 40), (t2, 60)],
                                                restingHeartRates: [dec29: 52],
                                                calendar: calendar)
        #expect(nights.count == 1)
        #expect(abs(nights[0].hrvMilliseconds - (40.0 * 60.0).squareRoot()) < 0.001)
        #expect(nights[0].restingHeartRate == 52)
    }

    @Test func readinessRoundTripsThroughPayload() {
        let r = ReadinessCalculator.compute(nights: steadyNights(), now: now, calendar: calendar)
        let decoded = RunPayload.decodeReadiness(RunPayload.encode([], readiness: r))
        #expect(decoded == r)
    }
}

struct SplitCalculatorTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

    /// Quarter-mile samples, each `secondsEach` long, back to back (optionally with gaps).
    private func quarterMiles(_ count: Int, secondsEach: TimeInterval = 120,
                              gapAfter: Int? = nil, gap: TimeInterval = 0) -> [DistanceSampleSpan] {
        var spans: [DistanceSampleSpan] = []
        var time = t0
        for i in 0..<count {
            spans.append(DistanceSampleSpan(start: time, end: time.addingTimeInterval(secondsEach), miles: 0.25))
            time = time.addingTimeInterval(secondsEach)
            if i == gapAfter { time = time.addingTimeInterval(gap) }
        }
        return spans
    }

    @Test func evenPaceGivesEqualSplits() {
        let splits = SplitCalculator.splits(samples: quarterMiles(12))
        #expect(splits.count == 3)
        #expect(splits.allSatisfy { abs($0.duration - 480) < 0.001 })
        #expect(splits.allSatisfy { !$0.isPartial })
        #expect(Fmt.pace(splits[0].paceSecondsPerMile) == "8:00")
    }

    @Test func pausesAreNotCounted() {
        // 60-second gap after the 6th sample (inside mile 2), covered by a pause event.
        let samples = quarterMiles(12, gapAfter: 5, gap: 60)
        let pauseStart = t0.addingTimeInterval(6 * 120)
        let pause = DateInterval(start: pauseStart, duration: 60)
        let splits = SplitCalculator.splits(samples: samples, paused: [pause])
        #expect(abs(splits[1].duration - 480) < 0.001)
        // Without the pause event, the gap counts as elapsed time.
        let unpaused = SplitCalculator.splits(samples: samples)
        #expect(abs(unpaused[1].duration - 540) < 0.001)
    }

    @Test func finalPartialSplit() {
        let splits = SplitCalculator.splits(samples: quarterMiles(10))   // 2.5 miles
        #expect(splits.count == 3)
        #expect(splits[2].isPartial)
        #expect(abs(splits[2].distanceMiles - 0.5) < 0.001)
        #expect(abs(splits[2].paceSecondsPerMile - 480) < 0.001)
    }

    @Test func boundaryInsideOneLongSample() {
        let sample = DistanceSampleSpan(start: t0, end: t0.addingTimeInterval(720), miles: 1.5)
        let splits = SplitCalculator.splits(samples: [sample])
        #expect(splits.count == 2)
        #expect(abs(splits[0].duration - 480) < 0.001)
        #expect(abs(splits[1].distanceMiles - 0.5) < 0.001)
    }

    @Test func heartRatePerSplit() {
        let hr: [(date: Date, bpm: Double)] = [
            (t0.addingTimeInterval(100), 140), (t0.addingTimeInterval(300), 150),
            (t0.addingTimeInterval(600), 160),
        ]
        let splits = SplitCalculator.splits(samples: quarterMiles(8), heartRates: hr)
        #expect(splits[0].averageHeartRate == 145)
        #expect(splits[1].averageHeartRate == 160)
    }
}

struct SplitDetailDetectionTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func constantSpeedChunksHaveNoPaceDetail() {
        // An importing app that saved 3.1 miles as 31 equal chunks at one speed.
        let spans = (0..<31).map { i in
            DistanceSampleSpan(start: t0.addingTimeInterval(Double(i) * 54),
                               end: t0.addingTimeInterval(Double(i + 1) * 54), miles: 0.1)
        }
        #expect(!SplitCalculator.hasPaceDetail(spans))
    }

    @Test func singleTotalHasNoPaceDetail() {
        let one = [DistanceSampleSpan(start: t0, end: t0.addingTimeInterval(1800), miles: 3.1)]
        #expect(!SplitCalculator.hasPaceDetail(one))
    }

    @Test func varyingSpeedHasPaceDetail() {
        let spans = (0..<30).map { i in
            DistanceSampleSpan(start: t0.addingTimeInterval(Double(i) * 10),
                               end: t0.addingTimeInterval(Double(i + 1) * 10),
                               miles: 0.017 + 0.002 * sin(Double(i)))
        }
        #expect(SplitCalculator.hasPaceDetail(spans))
    }

    @Test func routeIsScaledToWorkoutDistance() {
        // 1,609.344 m per point → 1 mile per step; workout says 3.15 miles for 3.0 of GPS.
        let points: [(date: Date, metersFromPrevious: Double)] = (0...3).map {
            (t0.addingTimeInterval(Double($0) * 480), $0 == 0 ? 0 : 1609.344)
        }
        let spans = SplitCalculator.spans(fromRoute: points, workoutMiles: 3.15)
        let total = spans.reduce(0) { $0 + $1.miles }
        #expect(spans.count == 3)
        #expect(abs(total - 3.15) < 0.0001)
    }
}
