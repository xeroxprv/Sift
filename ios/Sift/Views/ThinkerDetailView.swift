import SwiftUI

private struct ThinkerIdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

private struct ParsedTakeaway {
    let indexLabel: String
    let heading: String?
    let body: String
}

struct ThinkerDetailView: View {
    @EnvironmentObject private var politicsStore: PoliticsStore
    let thinker: ThinkerProfile

    @State private var activeSafariURL: ThinkerIdentifiableURL?
    @State private var liveStudies: [PolicySource] = []
    @State private var isLoadingLiveStudies = false
    @State private var hasLoadedLiveStudies = false

    private var syntheticParty: PoliticalParty {
        PoliticalParty(
            id: thinker.id,
            name: thinker.name,
            shortName: thinker.name,
            leader: thinker.role,
            spectrumLabel: "Research",
            leaning: nil,
            officialProgramUrl: thinker.videos.first?.url ?? thinker.studies.first?.url ?? "",
            proposals: thinker.coreIdeas
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                headerSection

                Divider()
                    .overlay(EditorialTheme.hairline)

                if !thinker.videos.isEmpty {
                    videoSection
                }

                if !thinker.coreIdeas.isEmpty {
                    ideasSection
                }

                if !thinker.academicDebates.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    debatesSection
                }

                studiesSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 36)
        }
        .background(EditorialTheme.canvas.ignoresSafeArea())
        .navigationTitle(thinker.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $activeSafariURL) { item in
            SafariView(url: item.url, entersReaderIfAvailable: false)
                .ignoresSafeArea()
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("PENSEURS & RECHERCHE ÉCONOMIQUE")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.tertiaryInk)

                Spacer()

                Text("DOSSIER")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(thinker.name)
                    .font(EditorialTheme.detailHeadline())
                    .foregroundStyle(EditorialTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text(thinker.role)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(thinker.focusLabel)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(EditorialTheme.ink)
                .lineSpacing(2)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(EditorialTheme.elevatedSurface)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(EditorialTheme.hairline, lineWidth: 0.65)
                )

            Text(thinker.bio)
                .font(EditorialTheme.bodyCopy())
                .foregroundStyle(EditorialTheme.ink.opacity(0.9))
                .lineSpacing(4.5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)

            HStack(spacing: 8) {
                Text("\(thinker.coreIdeas.count) mesures")
                    .monospacedDigit()
                Text("·")
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                Text("\(thinker.studies.count) études scientifiques")
                    .monospacedDigit()
                if !thinker.videos.isEmpty {
                    Text("·")
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                    Text("\(thinker.videos.count) interview")
                        .monospacedDigit()
                }
            }
            .font(EditorialTheme.caption())
            .foregroundStyle(EditorialTheme.secondaryInk)
            .padding(.top, 2)
        }
    }

    // MARK: - Featured Video Summary

    private var videoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("FEATURED VIDEO SUMMARY")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Spacer()

                if let count = thinker.videos.first?.keyTakeaways.count, count > 0 {
                    Text("\(count) takeaways")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }
            }

            ForEach(thinker.videos) { video in
                videoSummaryCard(video)
            }
        }
    }

    private func videoSummaryCard(_ video: ThinkerVideoSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            // Channel & metadata header
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(EditorialTheme.biasRight.opacity(0.14))
                        .frame(width: 32, height: 32)

                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(EditorialTheme.biasRight)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(video.channel.uppercased())
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(0.75)
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .lineLimit(1)

                    Text(video.timestampLabel)
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                        .lineLimit(2)
                }

                Spacer(minLength: 4)
            }

            Text(video.title)
                .font(.system(size: 19, weight: .semibold, design: .serif))
                .foregroundStyle(EditorialTheme.ink)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)

            Text(video.summary)
                .font(.system(size: 14.5, weight: .regular))
                .foregroundStyle(EditorialTheme.ink.opacity(0.88))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            if !video.keyTakeaways.isEmpty {
                Divider()
                    .overlay(EditorialTheme.hairline)

                VStack(alignment: .leading, spacing: 12) {
                    Text("KEY TAKEAWAYS")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.1)
                        .foregroundStyle(EditorialTheme.tertiaryInk)

                    let parsed = Array(video.keyTakeaways.enumerated()).map { idx, text in
                        parseTakeaway(text, index: idx + 1)
                    }

                    ForEach(Array(parsed.enumerated()), id: \.offset) { idx, item in
                        HStack(alignment: .top, spacing: 10) {
                            Text(item.indexLabel)
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                                .frame(width: 20, alignment: .leading)
                                .padding(.top, 2)

                            VStack(alignment: .leading, spacing: 3) {
                                if let heading = item.heading {
                                    Text(heading)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(EditorialTheme.ink)
                                        .fixedSize(horizontal: false, vertical: true)
                                }

                                Text(item.body)
                                    .font(.system(size: 13.5, weight: .regular))
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                                    .lineSpacing(3)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if idx < parsed.count - 1 {
                            Divider()
                                .overlay(EditorialTheme.hairline.opacity(0.6))
                                .padding(.leading, 30)
                        }
                    }
                }
            }

            if let url = URL(string: video.url) {
                Button {
                    activeSafariURL = ThinkerIdentifiableURL(url: url)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 11.5, weight: .bold))
                        Text("Watch Full Interview on YouTube")
                            .font(.system(size: 13.5, weight: .semibold))
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(EditorialTheme.canvas)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(EditorialTheme.ink)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(EditorialPressButtonStyle())
                .padding(.top, 2)
            }
        }
        .padding(16)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.75)
        )
    }

    // MARK: - Key Proposals & Feasibility

    private var ideasSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("KEY PROPOSALS & FEASIBILITY")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Spacer()

                Text("\(thinker.coreIdeas.count)")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            }

            VStack(spacing: 10) {
                ForEach(Array(thinker.coreIdeas.enumerated()), id: \.element.id) { index, idea in
                    NavigationLink {
                        ProposalDetailView(party: syntheticParty, proposal: idea)
                            .environmentObject(politicsStore)
                    } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 6) {
                                Text(idea.theme.uppercased())
                                    .font(.system(size: 10, weight: .semibold))
                                    .tracking(0.85)
                                    .foregroundStyle(EditorialTheme.tertiaryInk)
                                    .lineLimit(1)

                                Spacer()

                                Text(String(format: "%02d", index + 1))
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(EditorialTheme.tertiaryInk.opacity(0.85))
                            }

                            Text(idea.title)
                                .font(.system(size: 16, weight: .semibold, design: .serif))
                                .foregroundStyle(EditorialTheme.ink)
                                .lineSpacing(2)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(idea.summary)
                                .font(EditorialTheme.summaryCopy())
                                .foregroundStyle(EditorialTheme.secondaryInk)
                                .lineSpacing(2.5)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)

                            HStack(spacing: 6) {
                                Text("\(idea.sources.count) \(idea.sources.count == 1 ? "source" : "sources") · Feasibility & Evidence")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(EditorialTheme.tertiaryInk)

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(EditorialTheme.tertiaryInk)
                            }
                            .padding(.top, 2)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EditorialTheme.elevatedSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(EditorialTheme.hairline, lineWidth: 0.65)
                        )
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                }
            }
        }
    }

    // MARK: - Economic Debates & Limits

    private var debatesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ECONOMIC DEBATES & LIMITS")
                .font(EditorialTheme.metaLabel())
                .tracking(1.2)
                .foregroundStyle(EditorialTheme.secondaryInk)

            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(EditorialTheme.biasCenter.opacity(0.7))
                    .frame(width: 2.5)

                Text(thinker.academicDebates)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(EditorialTheme.ink.opacity(0.9))
                    .lineSpacing(4.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(EditorialTheme.elevatedSurface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.65)
            )
        }
    }

    // MARK: - Peer-Reviewed Studies & Sources

    private var studiesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("PEER-REVIEWED STUDIES & SOURCES")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Spacer()

                Text("\(thinker.studies.count) papers")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            }

            VStack(spacing: 10) {
                ForEach(thinker.studies) { src in
                    studyCard(src)
                }
            }

            if let firstIdea = thinker.coreIdeas.first {
                Button {
                    Task {
                        isLoadingLiveStudies = true
                        liveStudies = await politicsStore.fetchLiveStudies(for: firstIdea)
                        hasLoadedLiveStudies = true
                        isLoadingLiveStudies = false
                    }
                } label: {
                    HStack(spacing: 8) {
                        if isLoadingLiveStudies {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(EditorialTheme.secondaryInk)
                        } else {
                            Image(systemName: "books.vertical")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(EditorialTheme.secondaryInk)
                        }

                        Text(
                            hasLoadedLiveStudies
                                ? "Refresh Live Studies (OpenAlex & Crossref)"
                                : "Check Live Studies (OpenAlex & Crossref)"
                        )
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(EditorialTheme.ink)

                        Spacer()

                        if !isLoadingLiveStudies {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(EditorialTheme.elevatedSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(EditorialTheme.hairline, lineWidth: 0.7)
                    )
                }
                .disabled(isLoadingLiveStudies)
                .buttonStyle(EditorialPressButtonStyle())
                .padding(.top, 2)
            }

            if hasLoadedLiveStudies {
                if liveStudies.isEmpty && !isLoadingLiveStudies {
                    Text("No additional live studies returned right now.")
                        .font(EditorialTheme.caption())
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                        .padding(.top, 2)
                } else if !liveStudies.isEmpty {
                    HStack(alignment: .firstTextBaseline) {
                        Text("LIVE OPENALEX & CROSSREF")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(1.1)
                            .foregroundStyle(EditorialTheme.tertiaryInk)

                        Spacer()

                        Text("\(liveStudies.count) found")
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                    }
                    .padding(.top, 6)

                    VStack(spacing: 10) {
                        ForEach(liveStudies) { src in
                            studyCard(src)
                        }
                    }
                }
            }
        }
    }

    private func isAcademicStudy(_ source: PolicySource) -> Bool {
        let lowerKind = source.kind.lowercased()
        if lowerKind == "study" || lowerKind == "paper" || lowerKind == "academic" {
            return true
        }
        let lowerURL = source.url.lowercased()
        let academicTokens = [
            "doi.org", "cairn.info", "jstor.org", "sciencedirect.com",
            "wiley.com", "sagepub.com", "tandfonline.com", "openedition.org",
            "erudit.org", "springer.com", "nature.com", "science.org",
            "oup.com", "cambridge.org", "nber.org", "aeaweb.org",
            "ssrn.com", "arxiv.org", "hal.science", "plos.org",
            "pnas.org", "thelancet.com", "bmj.com", "nejm.org",
            "openalex.org", "crossref.org"
        ]
        return lowerURL.hasPrefix("10.") || academicTokens.contains { lowerURL.contains($0) }
    }

    private func studyCard(_ src: PolicySource) -> some View {
        let host = URL(string: src.url).flatMap(cleanHost(for:))

        return VStack(alignment: .leading, spacing: 9) {
            Button {
                if let url = URL(string: src.url) {
                    activeSafariURL = ThinkerIdentifiableURL(url: url)
                }
            } label: {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .center, spacing: 6) {
                        Text(sourceKindLabel(src.kind))
                            .font(.system(size: 9.5, weight: .semibold))
                            .tracking(0.8)
                            .foregroundStyle(EditorialTheme.tertiaryInk)

                        Text("·")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(EditorialTheme.tertiaryInk)

                        Text(src.publisherOrJournal)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(EditorialTheme.secondaryInk)
                            .lineLimit(1)

                        Spacer(minLength: 6)

                        if let year = src.year {
                            Text(String(year))
                                .font(.system(size: 10.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(EditorialTheme.secondaryInk)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(EditorialTheme.canvas)
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule()
                                        .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                                )
                                .fixedSize()
                        }
                    }

                    HStack(alignment: .top, spacing: 10) {
                        Text(src.title)
                            .font(.system(size: 15, weight: .semibold, design: .serif))
                            .foregroundStyle(EditorialTheme.ink)
                            .lineSpacing(2)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                            .padding(.top, 3)
                    }

                    if let host {
                        Text(host)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(EditorialPressButtonStyle())
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.65)
        )
    }

    // MARK: - Helpers

    private func parseTakeaway(_ raw: String, index: Int) -> ParsedTakeaway {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let numberLabel = String(format: "%02d", index)

        // Strip leading "1. ", "2) ", etc. so our editorial numeral stands cleanly alone
        let stripped: String
        if let range = trimmed.range(of: #"^\d+[\.\)]\s+"#, options: .regularExpression) {
            stripped = String(trimmed[range.upperBound...])
        } else {
            stripped = trimmed
        }

        if let colonRange = stripped.range(of: ": ") {
            let candidateHeading = String(stripped[..<colonRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            let candidateBody = String(stripped[colonRange.upperBound...]).trimmingCharacters(in: .whitespaces)
            if !candidateHeading.isEmpty, candidateHeading.count <= 85, !candidateBody.isEmpty {
                return ParsedTakeaway(indexLabel: numberLabel, heading: candidateHeading, body: candidateBody)
            }
        }

        return ParsedTakeaway(indexLabel: numberLabel, heading: nil, body: stripped)
    }

    private func sourceKindLabel(_ kind: String) -> String {
        switch kind.lowercased() {
        case "study": return "STUDY"
        case "institution": return "INSTITUTION"
        case "official": return "OFFICIAL"
        default: return "SOURCE"
        }
    }

    private func cleanHost(for url: URL) -> String? {
        guard let host = url.host else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
