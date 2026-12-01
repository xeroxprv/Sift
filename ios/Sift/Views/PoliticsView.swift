import SwiftUI

private struct PoliticsIdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

private struct ProposalRoute: Hashable {
    let party: PoliticalParty
    let proposal: PolicyProposal
}

struct PoliticsView: View {
    @StateObject private var politicsStore = PoliticsStore()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var modeNamespace
    @Namespace private var themeNamespace

    @State private var viewMode: ViewMode = .byParty
    @State private var selectedTheme: PoliticsTheme = .all
    @State private var activeSafariURL: PoliticsIdentifiableURL?

    enum ViewMode: String, CaseIterable, Identifiable {
        case byParty = "By Party"
        case byTheme = "By Theme"

        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        mastheadHeader
                            .padding(.horizontal, 20)
                            .padding(.top, 10)
                            .padding(.bottom, 12)

                        modeToggleBar
                            .padding(.horizontal, 20)
                            .padding(.bottom, 12)

                        themeFilterStrip
                            .padding(.bottom, 8)

                        Divider()
                            .overlay(EditorialTheme.hairline)

                        if let error = politicsStore.lastError {
                            Text(error)
                                .font(EditorialTheme.caption())
                                .foregroundStyle(EditorialTheme.secondaryInk)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 10)
                        }

                        if politicsStore.parties.isEmpty && politicsStore.thinkers.isEmpty {
                            emptyState
                        } else {
                            if !politicsStore.thinkers.isEmpty {
                                thinkersSection
                            }
                            if viewMode == .byParty {
                                byPartyContent
                            } else {
                                byThemeContent
                            }
                        }
                    }
                    .frame(width: proxy.size.width, alignment: .leading)
                    .padding(.bottom, 28)
                }
            }
            .background(EditorialTheme.canvas.ignoresSafeArea())
            .refreshable {
                await politicsStore.refresh()
            }
            .navigationBarHidden(true)
            .navigationDestination(for: ProposalRoute.self) { route in
                ProposalDetailView(party: route.party, proposal: route.proposal)
                    .environmentObject(politicsStore)
            }
            .navigationDestination(for: ThinkerProfile.self) { thinker in
                ThinkerDetailView(thinker: thinker)
                    .environmentObject(politicsStore)
            }
            .sheet(item: $activeSafariURL) { item in
                SafariView(url: item.url, entersReaderIfAvailable: false)
                    .ignoresSafeArea()
            }
        }
        .environmentObject(politicsStore)
    }

    // MARK: - Thinkers & Economic Research

    private var thinkersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("THINKERS & ECONOMIC RESEARCH")
                .font(EditorialTheme.metaLabel())
                .tracking(1.2)
                .foregroundStyle(EditorialTheme.secondaryInk)
                .padding(.horizontal, 20)
                .padding(.top, 16)

            ForEach(politicsStore.thinkers) { thinker in
                NavigationLink(value: thinker) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(thinker.name)
                                    .font(.system(size: 18, weight: .bold, design: .serif))
                                    .foregroundStyle(EditorialTheme.ink)
                                Text(thinker.role)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                            }
                            Spacer()
                            if let video = thinker.videos.first {
                                Label(video.timestampLabel.components(separatedBy: " ").last ?? "Video", systemImage: "play.rectangle.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(EditorialTheme.biasRight)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(EditorialTheme.biasRight.opacity(0.12))
                                    .clipShape(Capsule())
                            }
                        }

                        Text(thinker.bio)
                            .font(.system(size: 13.5))
                            .foregroundStyle(EditorialTheme.ink.opacity(0.88))
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)

                        HStack(spacing: 8) {
                            Text("\(thinker.coreIdeas.count) proposals")
                            Text("·")
                            Text("\(thinker.studies.count) peer-reviewed studies")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(EditorialTheme.secondaryInk)
                    }
                    .padding(14)
                    .background(EditorialTheme.elevatedSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(EditorialTheme.hairline, lineWidth: 0.75)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(EditorialPressButtonStyle())
                .padding(.horizontal, 20)
            }
        }
        .padding(.bottom, 6)
    }

    // MARK: - Header & Controls

    private var mastheadHeader: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 3) {
                Text("FRANCE · PROGRAMS & FEASIBILITY")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.4)
                    .foregroundStyle(EditorialTheme.tertiaryInk)

                Text("Politics")
                    .font(EditorialTheme.mastheadTitle())
                    .foregroundStyle(EditorialTheme.ink)
            }

            Spacer()

            if politicsStore.isRefreshing {
                ProgressView()
                    .controlSize(.small)
                    .tint(EditorialTheme.secondaryInk)
                    .padding(.bottom, 6)
            }
        }
    }

    private var modeToggleBar: some View {
        HStack(spacing: 4) {
            ForEach(ViewMode.allCases) { mode in
                let isSelected = viewMode == mode
                Button {
                    if reduceMotion {
                        viewMode = mode
                    } else {
                        withAnimation(EditorialMotion.spring) {
                            viewMode = mode
                        }
                    }
                } label: {
                    Text(mode.rawValue)
                        .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(EditorialTheme.ink)
                                    .matchedGeometryEffect(id: "politicsMode", in: modeNamespace)
                            }
                        }
                }
                .buttonStyle(EditorialPressButtonStyle())
            }
        }
        .padding(4)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(EditorialTheme.hairline, lineWidth: 0.5)
        )
    }

    private var themeFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(PoliticsTheme.allCases) { theme in
                    let isSelected = selectedTheme == theme
                    Button {
                        if reduceMotion {
                            selectedTheme = theme
                        } else {
                            withAnimation(EditorialMotion.spring) {
                                selectedTheme = theme
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: theme.systemImage)
                                .font(.system(size: 11, weight: .semibold))
                            Text(theme.displayName)
                                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        }
                        .foregroundStyle(isSelected ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6.5)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(EditorialTheme.ink)
                                    .matchedGeometryEffect(id: "politicsTheme", in: themeNamespace)
                            } else {
                                Capsule()
                                    .fill(EditorialTheme.elevatedSurface)
                            }
                        }
                        .overlay(
                            Capsule()
                                .stroke(EditorialTheme.hairline, lineWidth: isSelected ? 0 : 0.5)
                        )
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 2)
        }
    }

    // MARK: - By Party

    private var filteredParties: [(party: PoliticalParty, proposals: [PolicyProposal])] {
        politicsStore.parties.compactMap { party in
            let matching = party.proposals.filter { proposal in
                selectedTheme == .all || proposal.politicsTheme == selectedTheme
            }
            guard !matching.isEmpty else { return nil }
            return (party: party, proposals: matching)
        }
    }

    @ViewBuilder
    private var byPartyContent: some View {
        let items = filteredParties
        if items.isEmpty {
            noMatchingProposalsState
        } else {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(items, id: \.party.id) { entry in
                    partyCard(party: entry.party, proposals: entry.proposals)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
        }
    }

    private func partyCard(party: PoliticalParty, proposals: [PolicyProposal]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(party.shortName)
                            .font(EditorialTheme.metaLabel())
                            .tracking(1.0)
                            .foregroundStyle(EditorialTheme.canvas)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(EditorialTheme.ink)
                            .clipShape(Capsule())

                        Text(party.spectrumLabel)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(EditorialTheme.secondaryInk)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(EditorialTheme.canvas)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                            )
                    }

                    Text(party.name)
                        .font(EditorialTheme.heroHeadline())
                        .foregroundStyle(EditorialTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(party.leader)
                        .font(EditorialTheme.caption())
                        .foregroundStyle(EditorialTheme.secondaryInk)
                }

                Spacer()

                Text("\(proposals.count) \(proposals.count == 1 ? "proposal" : "proposals")")
                    .font(EditorialTheme.metaLabel())
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            }

            if let programURL = URL(string: party.officialProgramUrl) {
                Button {
                    activeSafariURL = PoliticsIdentifiableURL(url: programURL)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("Official Program")
                            .font(.system(size: 12.5, weight: .medium))
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(EditorialTheme.ink)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(EditorialTheme.canvas)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                    )
                }
                .buttonStyle(EditorialPressButtonStyle())
            }

            Divider()
                .overlay(EditorialTheme.hairline)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(proposals.enumerated()), id: \.element.id) { index, proposal in
                    NavigationLink(value: ProposalRoute(party: party, proposal: proposal)) {
                        proposalRow(proposal: proposal)
                    }
                    .buttonStyle(EditorialPressButtonStyle())

                    if index < proposals.count - 1 {
                        Divider()
                            .overlay(EditorialTheme.hairline)
                            .padding(.vertical, 10)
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

    private func proposalRow(proposal: PolicyProposal) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                if let theme = proposal.politicsTheme {
                    HStack(spacing: 4) {
                        Image(systemName: theme.systemImage)
                            .font(.system(size: 10, weight: .semibold))
                        Text(theme.displayName.uppercased())
                            .font(EditorialTheme.metaLabel())
                            .tracking(0.8)
                    }
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                }

                Text(proposal.title)
                    .font(EditorialTheme.cardHeadline())
                    .foregroundStyle(EditorialTheme.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Text(proposal.summary)
                    .font(EditorialTheme.summaryCopy())
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(EditorialTheme.tertiaryInk)
                .padding(.top, 4)
        }
        .contentShape(Rectangle())
    }

    // MARK: - By Theme

    @ViewBuilder
    private var byThemeContent: some View {
        let items = politicsStore.proposals(for: selectedTheme)
        if items.isEmpty {
            noMatchingProposalsState
        } else {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(items, id: \.proposal.id) { entry in
                    NavigationLink(value: ProposalRoute(party: entry.party, proposal: entry.proposal)) {
                        themeProposalCard(party: entry.party, proposal: entry.proposal)
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
        }
    }

    private func themeProposalCard(party: PoliticalParty, proposal: PolicyProposal) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(party.shortName)
                    .font(EditorialTheme.metaLabel())
                    .tracking(0.9)
                    .foregroundStyle(EditorialTheme.canvas)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(EditorialTheme.ink)
                    .clipShape(Capsule())

                Text(party.leader)
                    .font(EditorialTheme.caption())
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Spacer()

                Text(party.spectrumLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            }

            if let theme = proposal.politicsTheme {
                HStack(spacing: 4) {
                    Image(systemName: theme.systemImage)
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(theme.displayName.uppercased())
                        .font(EditorialTheme.metaLabel())
                        .tracking(0.8)
                }
                .foregroundStyle(EditorialTheme.secondaryInk)
            }

            Text(proposal.title)
                .font(EditorialTheme.cardHeadline())
                .foregroundStyle(EditorialTheme.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            Text(proposal.summary)
                .font(EditorialTheme.summaryCopy())
                .foregroundStyle(EditorialTheme.secondaryInk)
                .lineLimit(3)
                .multilineTextAlignment(.leading)

            HStack {
                Text("\(proposal.sources.count) sources · Feasibility & Evidence")
                    .font(EditorialTheme.caption())
                    .foregroundStyle(EditorialTheme.tertiaryInk)

                Spacer()

                Image(systemName: "arrow.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(EditorialTheme.secondaryInk)
            }
            .padding(.top, 2)
        }
        .padding(16)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.5)
        )
    }

    // MARK: - Empty States

    private var emptyState: some View {
        VStack(spacing: 10) {
            Text("No political programs loaded yet")
                .font(EditorialTheme.cardHeadline())
                .foregroundStyle(EditorialTheme.ink)
            Text("Pull down to refresh.")
                .font(EditorialTheme.summaryCopy())
                .foregroundStyle(EditorialTheme.secondaryInk)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 64)
    }

    private var noMatchingProposalsState: some View {
        VStack(spacing: 10) {
            Text("No proposals in this theme")
                .font(EditorialTheme.cardHeadline())
                .foregroundStyle(EditorialTheme.ink)
            Text("Select another theme filter above to view proposals.")
                .font(EditorialTheme.summaryCopy())
                .foregroundStyle(EditorialTheme.secondaryInk)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 56)
        .padding(.horizontal, 24)
    }
}
