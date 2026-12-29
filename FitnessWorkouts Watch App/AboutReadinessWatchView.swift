//
//  AboutReadinessWatchView.swift
//  FitnessWorkouts Watch App
//
//  A condensed "About this score" for the watch. The full version, with links to the
//  sources, is in the iPhone app.
//

import SwiftUI

struct AboutReadinessWatchView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(ReadinessAbout.summary)
                    .font(.footnote)

                header("How it works")
                ForEach(Array(ReadinessAbout.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(index + 1).").foregroundStyle(.secondary)
                        Text(step)
                    }
                    .font(.caption2)
                }

                header("Score bands")
                ForEach(ReadinessAbout.bands, id: \.status) { band in
                    HStack {
                        Text(band.status.title)
                            .foregroundStyle(band.status.color)
                        Spacer()
                        Text(band.score).foregroundStyle(.secondary)
                    }
                    .font(.caption2)
                }

                header("Keep in mind")
                ForEach(ReadinessAbout.limitations, id: \.self) { item in
                    Text("• \(item)").font(.caption2)
                }

                header("Sources")
                ForEach(ReadinessAbout.sources) { source in
                    Text(source.title).font(.caption2)
                }
                Text("Full references and links are in the iPhone app.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
        }
        .navigationTitle("About")
    }

    private func header(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .padding(.top, 4)
    }
}
