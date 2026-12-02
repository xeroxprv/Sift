import SwiftUI

private struct ProposalIdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

private enum EvidenceBlockKind {
    case empirical
    case supporting
    case contradicting

    var icon: String {
        switch self {
        case .empirical: return "doc.text.magnifyingglass"
        case .supporting: return "checkmark.circle"
        case .contradicting: return "exclamationmark.circle"
        }
    }

    var label: String {
        switch self {
        case .empirical: return "Recherche & Données Empiriques"
        case .supporting: return "Études & Arguments Pour"
        case .contradicting: return "Études & Arguments Contre / Limites"
        }
    }

    var accentColor: Color {
        switch self {
        case .empirical: return EditorialTheme.biasLeft
        case .supporting: return Color(red: 0.24, green: 0.52, blue: 0.38)
        case .contradicting: return EditorialTheme.biasRight
        }
    }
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
                VStack(alignment: .leading, spacing: 22) {
                    headerSection

                    sectionDivider

                    feasibilitySection

                    sectionDivider

                    evidenceSection

                    sectionDivider

                    liveStudiesSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 36)
                .frame(width: proxy.size.width, alignment: .leading)
            }
        }
        .background(EditorialTheme.canvas.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $activeURL) { item in
            SafariView(url: item.url, entersReaderIfAvailable: false)
                .ignoresSafeArea()
        }
    }

    private var sectionDivider: some View {
        Divider()
            .overlay(EditorialTheme.hairline)
            .padding(.vertical, 2)
    }

    // MARK: - Header & Official Source

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text(party.shortName)
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.0)
                    .foregroundStyle(EditorialTheme.canvas)
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 3.5)
                    .background(EditorialTheme.ink)
                    .clipShape(Capsule())

                Text(party.spectrumLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 3.5)
                    .background(EditorialTheme.elevatedSurface)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                    )

                Spacer(minLength: 4)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(party.name)
                    .font(.system(size: 15, weight: .semibold, design: .serif))
                    .foregroundStyle(EditorialTheme.ink)
                Text("Leader · \(party.leader)")
                    .font(EditorialTheme.caption())
                    .foregroundStyle(EditorialTheme.secondaryInk)
            }

            VStack(alignment: .leading, spacing: 8) {
                if let theme = proposal.politicsTheme {
                    HStack(spacing: 5) {
                        Image(systemName: theme.systemImage)
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(theme.displayName.uppercased())
                            .font(EditorialTheme.metaLabel())
                            .tracking(1.1)
                    }
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                }

                Text(proposal.title)
                    .font(EditorialTheme.detailHeadline())
                    .foregroundStyle(EditorialTheme.ink)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Text(proposal.summary)
                .font(EditorialTheme.bodyCopy())
                .foregroundStyle(EditorialTheme.ink.opacity(0.84))
                .lineSpacing(4.5)
                .fixedSize(horizontal: false, vertical: true)

            let sourceURLString = proposal.officialSourceUrl.isEmpty ? party.officialProgramUrl : proposal.officialSourceUrl
            if let url = URL(string: sourceURLString) {
                Button {
                    activeURL = ProposalIdentifiableURL(url: url)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(EditorialTheme.secondaryInk)
                            .frame(width: 26, height: 26)
                            .background(EditorialTheme.canvas)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                            )

                        VStack(alignment: .leading, spacing: 1.5) {
                            Text("Official Program Source")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(EditorialTheme.ink)
                            if let host = cleanHost(for: url) {
                                Text(host)
                                    .font(.system(size: 11, weight: .regular))
                                    .foregroundStyle(EditorialTheme.tertiaryInk)
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: 6)

                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(EditorialTheme.secondaryInk)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(EditorialTheme.elevatedSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                    )
                }
                .buttonStyle(EditorialPressButtonStyle())
                .padding(.top, 2)
            }
        }
    }

    // MARK: - Concrete Feasibility

    private var feasibilitySection: some View {
        let rows: [(icon: String, label: String, value: String)] = [
            ("eurosign.circle", "Budget", proposal.feasibility.budget),
            ("scale.3d", "Legal & EU Framework", proposal.feasibility.legalAndEU),
            ("calendar", "Timeline", proposal.feasibility.timeline),
            ("wrench.and.screwdriver", "Concrete Reality", proposal.feasibility.concreteReality)
        ].filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "checklist")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                Text("CONCRETE FEASIBILITY")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)
            }

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    feasibilityRow(
                        icon: row.icon,
                        label: row.label,
                        value: row.value
                    )
                    .padding(.horizontal, 15)
                    .padding(.vertical, 13)

                    if index < rows.count - 1 {
                        Divider()
                            .overlay(EditorialTheme.hairline)
                            .padding(.leading, 52)
                    }
                }
            }
            .background(EditorialTheme.elevatedSurface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
            )
        }
    }

    private func feasibilityRow(icon: String, label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(EditorialTheme.secondaryInk)
                .frame(width: 26, height: 26)
                .background(EditorialTheme.canvas)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                )
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 4) {
                Text(label.uppercased())
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Text(value)
                    .font(EditorialTheme.summaryCopy())
                    .foregroundStyle(EditorialTheme.ink.opacity(0.88))
                    .lineSpacing(3.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Scientific & Institutional Evidence

    private var evidenceSection: some View {
        let trimmedSummary = proposal.evidenceSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSupporting = proposal.supportingEvidence?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trimmedContradicting = proposal.contradictingEvidence?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let blocks: [(kind: EvidenceBlockKind, text: String)] = [
            (.empirical, trimmedSummary),
            (.supporting, trimmedSupporting),
            (.contradicting, trimmedContradicting)
        ].filter { !$0.text.isEmpty }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "books.vertical")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                Text("SCIENTIFIC & INSTITUTIONAL EVIDENCE")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)
                Spacer(minLength: 6)
                if !proposal.sources.isEmpty {
                    Text("\(proposal.sources.count) \(proposal.sources.count == 1 ? "source" : "sources")")
                        .font(EditorialTheme.caption())
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                        .monospacedDigit()
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    evidenceBlockCard(kind: block.kind, text: block.text)
                }
            }

            if !proposal.sources.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("CITED STUDIES & INSTITUTIONS")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.0)
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                        .padding(.top, 4)

                    sourcesListCard(proposal.sources)
                }
            }
        }
    }

    private func evidenceBlockCard(kind: EvidenceBlockKind, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(kind.accentColor)
                .frame(width: 3)
                .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 7) {
                    Image(systemName: kind.icon)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(kind.accentColor)
                        .frame(width: 22, height: 22)
                        .background(kind.accentColor.opacity(0.11))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

                    Text(kind.label)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(EditorialTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(text)
                    .font(.system(size: 14.5, weight: .regular))
                    .foregroundStyle(EditorialTheme.ink.opacity(0.88))
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.5)
        )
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
                    HStack {
                        Text("LIVE ACADEMIC RESULTS")
                            .font(EditorialTheme.metaLabel())
                            .tracking(1.2)
                            .foregroundStyle(EditorialTheme.secondaryInk)
                        Spacer()
                        if !liveStudies.isEmpty {
                            Text("\(liveStudies.count) \(liveStudies.count == 1 ? "study" : "studies")")
                                .font(EditorialTheme.caption())
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                                .monospacedDigit()
                        }
                    }

                    if liveStudies.isEmpty {
                        Text("No additional studies returned for this query right now.")
                            .font(EditorialTheme.caption())
                            .foregroundStyle(EditorialTheme.secondaryInk)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(EditorialTheme.elevatedSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                            )
                    } else {
                        sourcesListCard(liveStudies)
                    }
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }

    // MARK: - Source Link Rows

    private func sourcesListCard(_ sources: [PolicySource]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(sources.enumerated()), id: \.element.id) { index, source in
                sourceRow(source)

                if index < sources.count - 1 {
                    Divider()
                        .overlay(EditorialTheme.hairline)
                        .padding(.horizontal, 14)
                }
            }
        }
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.5)
        )
    }

    private func sourceKindTint(_ kind: String) -> Color {
        switch kind.lowercased() {
        case "study", "paper", "academic":
            return EditorialTheme.biasLeft
        case "official":
            return EditorialTheme.ink
        default:
            return EditorialTheme.secondaryInk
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

    private func sourceRow(_ source: PolicySource) -> some View {
        let validURL = URL(string: source.url)
        let kindTint = sourceKindTint(source.kind)

        return VStack(alignment: .leading, spacing: 8) {
            Button {
                if let url = validURL {
                    activeURL = ProposalIdentifiableURL(url: url)
                }
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(source.kind.uppercased())
                                .font(.system(size: 9.5, weight: .semibold))
                                .tracking(0.6)
                                .foregroundStyle(kindTint)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 2)
                                .background(kindTint.opacity(0.10))
                                .clipShape(Capsule())

                            if let year = source.year {
                                Text(String(year))
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(EditorialTheme.tertiaryInk)
                                    .monospacedDigit()
                            }

                            if !source.publisherOrJournal.isEmpty {
                                Text("· \(source.publisherOrJournal)")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                        }

                        Text(source.title)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(EditorialTheme.ink)
                            .lineSpacing(2)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        if let url = validURL, let host = cleanHost(for: url) {
                            Text(host)
                                .font(.system(size: 11, weight: .regular))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if validURL != nil {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(EditorialTheme.secondaryInk)
                            .frame(width: 26, height: 26)
                            .background(EditorialTheme.canvas)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                            )
                            .padding(.top, 1)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(EditorialPressButtonStyle())
            .disabled(validURL == nil)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func cleanHost(for url: URL) -> String? {
        guard let host = url.host, !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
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
