//
//  ReadinessAbout.swift
//  "About this score" content, shared by the iPhone and watch Readiness screens so both
//  explain the method the same way.
//

import Foundation

nonisolated enum ReadinessAbout {
    struct Source: Identifiable, Hashable, Sendable {
        let title: String
        let detail: String
        let url: URL?
        var id: String { title }
    }

    static let summary = """
    Readiness compares your recent overnight heart rate variability (HRV) and resting heart rate \
    with your own normal levels. It uses a method from published sports-science research for \
    monitoring how well athletes are recovering from training.
    """

    static let steps: [String] = [
        "Each night, the app averages the HRV readings your Apple Watch took while you were asleep. Apple Watch measures HRV as SDNN, in milliseconds.",
        "HRV values are log-transformed (natural log), the standard way to keep unusually high or low nights from skewing the averages.",
        "Your baseline is the average and spread of your nightly values over the last 60 days.",
        "Your current trend is the average of the last 7 days. A single night is noisy; a 7-day average is more reliable.",
        "The difference between your 7-day trend and your baseline is expressed in standard deviations (a z-score). Your normal range is the baseline ± 0.5 standard deviations.",
        "Resting heart rate is compared the same way, but inverted: a lower resting heart rate than usual counts in your favor. HRV counts for 60% and resting heart rate for 40%.",
        "The score is 75 + 15 × z, kept between 0 and 100, so a normal day lands around 75.",
    ]

    static let bands: [(score: String, status: ReadinessStatus)] = [
        ("83–100", .primed),
        ("68–82", .balanced),
        ("60–67", .strained),
        ("Below 60", .low),
    ]

    static let requirements = """
    A score appears after at least \(ReadinessCalculator.minimumBaselineNights) nights of overnight HRV \
    in the last 60 days, including \(ReadinessCalculator.minimumTrendNights) in the past week. Wear your \
    watch to bed with Sleep set up in the Health app; Apple Watch takes only a few HRV readings each night.
    """

    static let limitations: [String] = [
        "This is training guidance for general wellness, not medical advice, and it can't diagnose any condition.",
        "HRV is affected by alcohol, illness, stress, travel, late meals and how you slept, as well as training.",
        "A score far above your normal while you feel run down can be a sign of deep fatigue rather than great recovery.",
        "How you feel matters. Use the score as one input alongside your own sense of energy and soreness.",
        "Your score is calculated on your iPhone from your own Health data. Nothing is sent anywhere else.",
    ]

    static let sources: [Source] = [
        Source(title: "Plews DJ, Laursen PB, Kilding AE, Buchheit M (2012)",
               detail: "Heart rate variability in elite triathletes, is variation in variability the key to effective training? A case comparison. European Journal of Applied Physiology 112:3729–3741.",
               url: URL(string: "https://doi.org/10.1007/s00421-012-2354-4")),
        Source(title: "Plews DJ, Laursen PB, Le Meur Y, Hausswirth C, Kilding AE, Buchheit M (2014)",
               detail: "Monitoring training with heart-rate variability: how much compliance is needed for valid assessment? International Journal of Sports Physiology and Performance.",
               url: nil),
        Source(title: "Buchheit M (2014)",
               detail: "Monitoring training status with HR measures: do all roads lead to Rome? Frontiers in Physiology.",
               url: URL(string: "https://pmc.ncbi.nlm.nih.gov/articles/PMC3936188/")),
        Source(title: "Australian Institute of Sport",
               detail: "Heart Rate Variability in Athletes: Best Practice Guidelines — recommends 7-day rolling averages with smallest worthwhile changes.",
               url: URL(string: "https://www.ais.gov.au/__data/assets/pdf_file/0013/1130260/HRV-BPG_FINAL.pdf")),
        Source(title: "Apple HealthKit",
               detail: "Heart rate variability (SDNN) recorded by Apple Watch.",
               url: URL(string: "https://developer.apple.com/documentation/healthkit/hkquantitytypeidentifier/heartratevariabilitysdnn")),
    ]

    static let independence = """
    This score is the app's own implementation of the published method above. It isn't affiliated \
    with, endorsed by, or a copy of any wearable company's readiness or recovery score.
    """
}
