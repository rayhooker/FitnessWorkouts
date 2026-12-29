//
//  RunPayload.swift
//  The dictionary format the iPhone app uses to send run history to the watch
//  over WatchConnectivity.
//

import Foundation

nonisolated enum RunPayload {
    static let runsKey = "runs"
    static let sentAtKey = "sentAt"
    static let readinessKey = "readiness"
    /// Message key the watch sends to ask the iPhone for fresh history.
    static let requestKey = "requestRuns"

    static func encode(_ runs: [RunSummary],
                       readiness: ReadinessResult? = nil,
                       sentAt: Date = .now) -> [String: Any] {
        let data = (try? JSONEncoder().encode(runs)) ?? Data()
        var payload: [String: Any] = [runsKey: data, sentAtKey: sentAt]
        if let readiness, let readinessData = try? JSONEncoder().encode(readiness) {
            payload[readinessKey] = readinessData
        }
        return payload
    }

    static func decodeReadiness(_ dictionary: [String: Any]) -> ReadinessResult? {
        guard let data = dictionary[readinessKey] as? Data else { return nil }
        return try? JSONDecoder().decode(ReadinessResult.self, from: data)
    }

    static func decode(_ dictionary: [String: Any]) -> (runs: [RunSummary], sentAt: Date)? {
        guard let data = dictionary[runsKey] as? Data,
              let runs = try? JSONDecoder().decode([RunSummary].self, from: data) else { return nil }
        return (runs, dictionary[sentAtKey] as? Date ?? .now)
    }
}

/// One row of the Sync Status screens (shown on both iPhone and watch).
nonisolated struct SyncStatusLine: Identifiable, Hashable, Sendable {
    let label: String
    let value: String
    var id: String { label }
}
