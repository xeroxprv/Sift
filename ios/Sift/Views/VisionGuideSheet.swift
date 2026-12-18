import SwiftUI

struct VisionGuideSheet: View {
    @Environment(\.dismiss) private var dismiss
    var story: StoryItem? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let story {
                        storyContextCard(for: story)
                    }

                    methodologyCard

                    Rectangle()
                        .fill(EditorialTheme.ink)
                        .frame(height: 1.5)
                        .padding(.top, 4)

                    Text("How Left, Center & Right See the News")
                        .font(.system(size: 26, weight: .bold, design: .serif))
                        .foregroundStyle(EditorialTheme.ink)
                        .lineSpacing(3)

                    Text("News outlets rarely invent facts out of thin air—more often, they choose which facts to lead with, which values to prioritize, and which trade-offs matter most.")
                        .font(.system(size: 16, weight: .regular, design: .serif))
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .lineSpacing(4)
                        .padding(.bottom, 6)
                        .overlay(alignment: .bottom) {
                            Divider().overlay(EditorialTheme.hairline)
                        }

                    lensCard(
                        title: "The Left",
                        color: EditorialTheme.biasLeft,
                        priorities: "Social equality, public services, collective rights, consumer & worker protections, environmental regulation.",
                        focus: "Tends to ask how a policy or event affects vulnerable groups, wages, civil liberties, or long-term systemic fairness.",
                        blindspot: "Can sometimes underestimate budget constraints, market incentives, or execution friction."
                    )

                    lensCard(
                        title: "The Center",
                        color: EditorialTheme.biasCenter,
                        priorities: "Institutional stability, rule of law, consensus facts, measurable trade-offs, diplomatic balance.",
                        focus: "Tends to emphasize legal procedure, expert consensus, economic feasibility, and bridging competing viewpoints.",
                        blindspot: "Can sometimes favor the status quo or understate urgency felt by voters on either side."
                    )

                    lensCard(
                        title: "The Right",
                        color: EditorialTheme.biasRight,
                        priorities: "Individual responsibility, fiscal discipline, free markets, public order, national sovereignty.",
                        focus: "Tends to ask whether a measure respects taxpayers, rewards initiative, preserves order, or expands state reach too far.",
                        blindspot: "Can sometimes understate structural barriers, inequality, or the need for coordinated public action."
                    )

                    Text("Inside every Sift story, the Left · Center · Right section applies these lenses directly to that topic—using multi-source outlet framing and on-device analysis when available.")
                        .font(EditorialTheme.caption())
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                        .lineSpacing(3)
                        .padding(.top, 4)
                }
                .padding(20)
            }
            .background(EditorialTheme.canvas.ignoresSafeArea())
            .navigationTitle("Editorial Lenses")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    @ViewBuilder
    private func storyContextCard(for story: StoryItem) -> some View {
        let placed = story.visionComparison?.placedBias ?? story.leadSource.bias
        let baseline = story.leadSource.bias
        let reason = story.visionComparison?.placementReason
            ?? story.visionComparison?.keyDifference
            ?? (placed != baseline
                ? "Placed in \(placed.label) for this specific article based on its framing, compared to \(story.leadSource.name)’s usual \(baseline.label) editorial line."
                : "Placed in \(placed.label): this article’s framing aligns with \(story.leadSource.name)’s usual \(baseline.label) editorial line.")

        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("THIS ARTICLE · CASE-BY-CASE")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(EditorialTheme.tertiaryInk)

                HStack(spacing: 8) {
                    SubtleBiasTag(bias: placed)
                    if placed != baseline {
                        Text("Shifted from outlet baseline")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                    }
                }

                Text(reason)
                    .font(.system(size: 15.5, weight: .regular, design: .serif))
                    .foregroundStyle(EditorialTheme.ink)
                    .lineSpacing(4)
            }

            Divider()
                .overlay(EditorialTheme.hairline)

            VStack(alignment: .leading, spacing: 6) {
                Text("OUTLET EDITORIAL LINE")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(EditorialTheme.tertiaryInk)

                HStack(spacing: 8) {
                    Text(story.leadSource.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(EditorialTheme.ink)
                    SubtleBiasTag(bias: baseline)
                }

                if let ownership = story.leadSource.ownership, !ownership.isEmpty {
                    Text("Ownership: \(ownership) · \(story.leadSource.factuality.label)")
                        .font(EditorialTheme.caption())
                        .foregroundStyle(EditorialTheme.secondaryInk)
                } else {
                    Text(story.leadSource.factuality.label)
                        .font(EditorialTheme.caption())
                        .foregroundStyle(EditorialTheme.secondaryInk)
                }
            }
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) {
            Rectangle().fill(EditorialTheme.ink).frame(height: 1.5)
        }
        .overlay(alignment: .bottom) {
            Divider().overlay(EditorialTheme.hairline)
        }
    }

    private var methodologyCard: some View {
        lensCard(
            title: "How Sift Places Outlets & Articles",
            color: EditorialTheme.biasCenter,
            priorities: "5-point editorial grid (Left, Lean Left, Center, Lean Right, Right) calibrated from recurring editorial line, ownership, and factuality.",
            focus: "Each story starts from its outlet’s baseline and is adjusted article-by-article based on framing, vocabulary, and factual neutrality.",
            blindspot: "Outlet labels reflect recurring editorial tendencies; individual reports can still be purely factual or more opinionated."
        )
    }

    private func lensCard(
        title: String,
        color: Color,
        priorities: String,
        focus: String,
        blindspot: String
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Rectangle()
                .fill(color)
                .frame(width: 2)

            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 18, weight: .bold, design: .serif))
                    .foregroundStyle(EditorialTheme.ink)

                detailLine(label: "Core Priorities", value: priorities)
                detailLine(label: "Typical Focus", value: focus)
                detailLine(label: "Common Blindspot", value: blindspot)
            }
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Divider().overlay(EditorialTheme.hairline)
        }
    }

    private func detailLine(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(EditorialTheme.tertiaryInk)
            Text(value)
                .font(.system(size: 15.5, weight: .regular, design: .serif))
                .foregroundStyle(EditorialTheme.ink.opacity(0.92))
                .lineSpacing(3.5)
        }
    }
}
