//
//  AboutReadinessView.swift
//  FitnessWorkouts (iPhone / iPad)
//

import SwiftUI

struct AboutReadinessView: View {
    var body: some View {
        List {
            Section {
                Text(ReadinessAbout.summary)
            }

            Section("How it's calculated") {
                ForEach(Array(ReadinessAbout.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(index + 1).")
                            .font(.body.monospacedDigit().weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(step)
                    }
                }
            }

            Section("What the score means") {
                ForEach(ReadinessAbout.bands, id: \.status) { band in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: band.status.systemImage)
                            .foregroundStyle(band.status.color)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(band.status.title).font(.headline)
                                Spacer()
                                Text(band.score)
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Text(band.status.guidance)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            Section("Getting a score") {
                Text(ReadinessAbout.requirements)
            }

            Section("Keep in mind") {
                ForEach(ReadinessAbout.limitations, id: \.self) { item in
                    Label(item, systemImage: "info.circle")
                        .labelStyle(BulletLabelStyle())
                }
            }

            Section {
                ForEach(ReadinessAbout.sources) { source in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(source.title).font(.subheadline.weight(.semibold))
                        Text(source.detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        if let url = source.url {
                            Link(destination: url) {
                                Label("Open", systemImage: "arrow.up.right.square")
                                    .font(.footnote)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("Sources")
            } footer: {
                Text(ReadinessAbout.independence)
            }
        }
        .navigationTitle("About this score")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Icon aligned to the first line of wrapped text.
private struct BulletLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            configuration.icon.foregroundStyle(.secondary)
            configuration.title
        }
    }
}

#Preview {
    NavigationStack { AboutReadinessView() }
}
