import SwiftUI

private struct ProposalIdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct ProposalDetailView: View {
    @EnvironmentObject private var politicsStore: PoliticsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let party: PoliticalParty
    let proposal: PolicyProposal

    @State private var activeURL: ProposalIdentifiableURL?
    @State private var liveStudies: [PolicySource] = []
    @State private var isLoadingLiveStudies = false
    @State private var hasCheckedLiveStudies = false

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 20) {
                    headerSection

                    Divider()
                        .overlay(EditorialTheme.hairline)

                    feasibilityCard

                    evidenceCard

                    liveStudiesSection
                }
                .frame(width: proxy.size.width - 40, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
        }
        .background(EditorialTheme.canvas.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $activeURL) { item in
            SafariView(url: item.url, entersReaderIfAvailable: false)
                .ignoresSafeArea()
        }
    }

    // MARK: - Header & Official Source

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(party.shortName)
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.0)
                    .foregroundStyle(EditorialTheme.canvas)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(EditorialTheme.ink)
                    .clipShape(Capsule())

                Text(party.spectrumLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(EditorialTheme.elevatedSurface)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                    )

                Spacer()
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(party.name)
                    .font(.system(size: 15, weight: .semibold, design: .serif))
                    .foregroundStyle(EditorialTheme.ink)
                Text("Leader: \(party.leader)")
                    .font(EditorialTheme.caption())
                    .foregroundStyle(EditorialTheme.secondaryInk)
            }

            if let theme = proposal.politicsTheme {
                HStack(spacing: 5) {
                    Image(systemName: theme.systemImage)
                        .font(.system(size: 11, weight: .semibold))
                    Text(theme.displayName.uppercased())
                        .font(EditorialTheme.metaLabel())
                        .tracking(1.0)
                }
                .foregroundStyle(EditorialTheme.tertiaryInk)
                .padding(.top, 2)
            }

            Text(proposal.title)
                .font(EditorialTheme.detailHeadline())
                .foregroundStyle(EditorialTheme.ink)
                .fixedSize(horizontal: false, vertical: true)

            Text(proposal.summary)
                .font(EditorialTheme.bodyCopy())
                .foregroundStyle(EditorialTheme.secondaryInk)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            let sourceURLString = proposal.officialSourceUrl.isEmpty ? party.officialProgramUrl : proposal.officialSourceUrl
            if let url = URL(string: sourceURLString) {
                Button {
                    activeURL = ProposalIdentifiableURL(url: url)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Official Program Source")
                            .font(.system(size: 13.5, weight: .semibold))
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(EditorialTheme.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(EditorialTheme.elevatedSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                    )
                }
                .buttonStyle(EditorialPressButtonStyle())
                .padding(.top, 4)
            }
        }
    }

    // MARK: - Concrete Feasibility

    private var feasibilityCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "checklist")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                Text("CONCRETE FEASIBILITY")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)
            }

            VStack(alignment: .leading, spacing: 14) {
                feasibilityRow(
                    icon: "eurosign.circle",
                    label: "Budget",
                    value: proposal.feasibility.budget
                )
                Divider().overlay(EditorialTheme.hairline)
                feasibilityRow(
                    icon: "scale.3d",
                    label: "Legal & EU Framework",
                    value: proposal.feasibility.legalAndEU
                )
                Divider().overlay(EditorialTheme.hairline)
                feasibilityRow(
                    icon: "calendar",
                    label: "Timeline",
                    value: proposal.feasibility.timeline
                )
                Divider().overlay(EditorialTheme.hairline)
                feasibilityRow(
                    icon: "wrench.and.screwdriver",
                    label: "Concrete Reality",
                    value: proposal.feasibility.concreteReality
                )
            }
        }
        .padding(16)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.5)
        )
    }

    private func feasibilityRow(icon: String, label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(EditorialTheme.secondaryInk)
                .frame(width: 20, alignment: .center)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)

                Text(value)
                    .font(EditorialTheme.summaryCopy())
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Scientific & Institutional Evidence

    private var evidenceCard: some View {
        let trimmedSummary = proposal.evidenceSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSupporting = proposal.supportingEvidence?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trimmedContradicting = proposal.contradictingEvidence?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let blocks: [(icon: String, label: String, text: String)] = [
            ("doc.text.magnifyingglass", "Recherche & Données Empiriques", trimmedSummary),
            ("checkmark.circle", "Études & Arguments Pour", trimmedSupporting),
            ("exclamationmark.circle", "Études & Arguments Contre / Limites", trimmedContradicting)
        ].filter { !$0.text.isEmpty }

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "books.vertical")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                Text("SCIENTIFIC & INSTITUTIONAL EVIDENCE")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)
            }

            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                if index > 0 {
                    Divider()
                        .overlay(EditorialTheme.hairline)
                }
                evidenceBlock(icon: block.icon, label: block.label, text: block.text)
            }

            if !proposal.sources.isEmpty {
                Divider()
                    .overlay(EditorialTheme.hairline)

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(proposal.sources) { source in
                        sourceRow(source)
                    }
                }
            }
        }
        .padding(16)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.5)
        )
    }

    private func evidenceBlock(icon: String, label: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                Text(label)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)
            }

            Text(text)
                .font(EditorialTheme.bodyCopy())
                .foregroundStyle(EditorialTheme.secondaryInk)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Live Studies (OpenAlex & Crossref)

    private var liveStudiesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                Task {
                    await loadLiveStudies()
                }
            } label: {
                HStack(spacing: 8) {
                    if isLoadingLiveStudies {
                        ProgressView()
                            .controlSize(.small)
                            .tint(EditorialTheme.canvas)
                    } else {
                        Image(systemName: "magnifyingglass.circle")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    Text(isLoadingLiveStudies ? "Searching OpenAlex & Crossref…" : "Check Live Studies (OpenAlex & Crossref)")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(EditorialTheme.canvas)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .padding(.horizontal, 16)
                .background(EditorialTheme.ink)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(EditorialPressButtonStyle())
            .disabled(isLoadingLiveStudies)

            if hasCheckedLiveStudies {
                VStack(alignment: .leading, spacing: 10) {
                    Text("LIVE ACADEMIC RESULTS")
                        .font(EditorialTheme.metaLabel())
                        .tracking(1.2)
                        .foregroundStyle(EditorialTheme.secondaryInk)

                    if liveStudies.isEmpty {
                        Text("No additional studies returned for this query right now.")
                            .font(EditorialTheme.caption())
                            .foregroundStyle(EditorialTheme.secondaryInk)
                    } else {
                        ForEach(liveStudies) { study in
                            sourceRow(study)
                        }
                    }
                }
                .padding(16)
                .background(EditorialTheme.elevatedSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                )
            }
        }
    }

    private func sourceRow(_ source: PolicySource) -> some View {
        let validURL = URL(string: source.url)
        return Button {
            if let url = validURL {
                activeURL = ProposalIdentifiableURL(url: url)
            }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(source.title)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(EditorialTheme.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 6) {
                        Text(source.publisherOrJournal)
                            .font(EditorialTheme.caption())
                            .foregroundStyle(EditorialTheme.secondaryInk)

                        if let year = source.year {
                            Text("· \(String(year))")
                                .font(EditorialTheme.caption())
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                        }

                        Text("· \(source.kind.uppercased())")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if validURL != nil {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .padding(.top, 2)
                }
            }
            .padding(10)
            .background(EditorialTheme.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
            )
        }
        .buttonStyle(EditorialPressButtonStyle())
        .disabled(validURL == nil)
    }

    private func loadLiveStudies() async {
        guard !isLoadingLiveStudies else { return }
        isLoadingLiveStudies = true
        let fetched = await politicsStore.fetchLiveStudies(for: proposal)
        if reduceMotion {
            liveStudies = fetched
            hasCheckedLiveStudies = true
            isLoadingLiveStudies = false
        } else {
            withAnimation(EditorialMotion.spring) {
                liveStudies = fetched
                hasCheckedLiveStudies = true
                isLoadingLiveStudies = false
            }
        }
    }
}
