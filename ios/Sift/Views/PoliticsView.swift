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
    @State private var searchText: String = ""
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
                            .padding(.bottom, 10)

                        politicsSearchBar
                            .padding(.horizontal, 20)
                            .padding(.bottom, 10)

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

                                Divider()
                                    .overlay(EditorialTheme.hairline)
                                    .padding(.horizontal, 20)
                                    .padding(.top, 8)
                            }

                            if viewMode == .byParty {
                                byPartyContent
                            } else {
                                byThemeContent
                            }
                        }
                    }
                    .frame(width: proxy.size.width, alignment: .leading)
                    .padding(.bottom, 32)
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
            .navigationDestination(for: PoliticalParty.self) { party in
                PartyDetailView(party: party, initialTheme: selectedTheme)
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
            HStack(alignment: .firstTextBaseline) {
                Text("THINKERS & ECONOMIC RESEARCH")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Spacer()

                Text("DOSSIER")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            ForEach(politicsStore.thinkers) { thinker in
                NavigationLink(value: thinker) {
                    thinkerCard(thinker)
                }
                .buttonStyle(EditorialPressButtonStyle())
                .padding(.horizontal, 20)
            }
        }
        .padding(.bottom, 12)
    }

    private func thinkerCard(_ thinker: ThinkerProfile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Text(thinker.focusLabel)
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.4)
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .lineLimit(1)

                Spacer(minLength: 8)

                if thinker.videos.first != nil {
                    HStack(spacing: 4) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(EditorialTheme.biasRight)
                        Text("INTERVIEW")
                            .font(.system(size: 9.5, weight: .semibold))
                            .tracking(0.7)
                            .foregroundStyle(EditorialTheme.ink)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(EditorialTheme.canvas)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                    )
                    .fixedSize()
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(thinker.name)
                    .font(.system(size: 20, weight: .semibold, design: .serif))
                    .foregroundStyle(EditorialTheme.ink)

                Text(thinker.role)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(thinker.bio)
                .font(EditorialTheme.summaryCopy())
                .foregroundStyle(EditorialTheme.ink.opacity(0.84))
                .lineSpacing(3)
                .lineLimit(3)
                .multilineTextAlignment(.leading)

            Divider()
                .overlay(EditorialTheme.hairline.opacity(0.8))

            HStack(spacing: 6) {
                Text("\(thinker.coreIdeas.count) proposals")
                    .monospacedDigit()
                Text("·")
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                Text("\(thinker.studies.count) studies")
                    .monospacedDigit()
                if !thinker.videos.isEmpty {
                    Text("·")
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                    Text("\(thinker.videos.count) video")
                        .monospacedDigit()
                }

                Spacer(minLength: 6)

                HStack(spacing: 4) {
                    Text("Dossier")
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(EditorialTheme.ink)
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(EditorialTheme.secondaryInk)
        }
        .padding(16)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.75)
        )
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
            } else if !politicsStore.parties.isEmpty {
                Text("\(politicsStore.parties.count) CANDIDATES")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.0)
                    .monospacedDigit()
                    .foregroundStyle(EditorialTheme.tertiaryInk)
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
                        .padding(.vertical, 8.5)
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
        .padding(3.5)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(EditorialTheme.hairline, lineWidth: 0.6)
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
                                .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                                .lineLimit(1)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(isSelected ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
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
                                .stroke(EditorialTheme.hairline, lineWidth: isSelected ? 0 : 0.6)
                        )
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 3)
        }
    }

    private var politicsSearchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(EditorialTheme.tertiaryInk)

            TextField("Search candidates or proposals…", text: $searchText)
                .font(.system(size: 14))
                .foregroundStyle(EditorialTheme.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8.5)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.6)
        )
    }

    // MARK: - By Party

    private var filteredParties: [(party: PoliticalParty, proposals: [PolicyProposal])] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return politicsStore.parties.compactMap { party in
            let partyMatch = !q.isEmpty && (
                party.name.lowercased().contains(q)
                || party.shortName.lowercased().contains(q)
                || party.leader.lowercased().contains(q)
            )
            let matching = party.proposals.filter { proposal in
                guard matchesSelectedTheme(proposal) else { return false }
                if q.isEmpty || partyMatch { return true }
                return proposal.title.lowercased().contains(q)
                    || proposal.summary.lowercased().contains(q)
                    || proposal.theme.lowercased().contains(q)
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
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(selectedTheme == .all ? "PARTIES & CANDIDATES" : selectedTheme.displayName.uppercased())
                        .font(EditorialTheme.metaLabel())
                        .tracking(1.2)
                        .foregroundStyle(EditorialTheme.secondaryInk)

                    Spacer()

                    Text("\(items.count) \(items.count == 1 ? "program" : "programs")")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }
                .padding(.bottom, 2)

                ForEach(items, id: \.party.id) { entry in
                    partyCard(party: entry.party, proposals: entry.proposals)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
        }
    }

    private func partyCard(party: PoliticalParty, proposals: [PolicyProposal]) -> some View {
        let showsDistinctShortName = party.shortName.caseInsensitiveCompare(party.name) != .orderedSame

        return NavigationLink(value: party) {
            VStack(alignment: .leading, spacing: 8) {
                // Top metadata bar: spectrum + tabular proposal count
                HStack(spacing: 6) {
                    Circle()
                        .fill(spectrumColor(for: party.spectrumLabel))
                        .frame(width: 6, height: 6)

                    Text(party.spectrumLabel)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    Text("\(proposals.count) \(proposals.count == 1 ? "proposal" : "proposals")")
                        .font(.system(size: 11.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                        .fixedSize()
                }

                // Identity row: party name + short code + prominent leader + chevron
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            Text(party.name)
                                .font(.system(size: 18.5, weight: .semibold, design: .serif))
                                .foregroundStyle(EditorialTheme.ink)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)

                            if showsDistinctShortName {
                                Text(party.shortName)
                                    .font(.system(size: 10, weight: .semibold))
                                    .tracking(0.6)
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                                    .padding(.horizontal, 6.5)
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

                        Text(party.leader)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(EditorialTheme.secondaryInk)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 13)
            .background(EditorialTheme.elevatedSurface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.6)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(EditorialPressButtonStyle())
    }

    // MARK: - By Theme

    private var filteredThemeProposals: [(party: PoliticalParty, proposal: PolicyProposal)] {
        politicsStore.parties.flatMap { party in
            party.proposals.compactMap { proposal in
                matchesSelectedTheme(proposal) ? (party: party, proposal: proposal) : nil
            }
        }
    }

    @ViewBuilder
    private var byThemeContent: some View {
        let items = filteredThemeProposals
        if items.isEmpty {
            noMatchingProposalsState
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(selectedTheme == .all ? "ALL PROPOSALS" : selectedTheme.displayName.uppercased())
                        .font(EditorialTheme.metaLabel())
                        .tracking(1.2)
                        .foregroundStyle(EditorialTheme.secondaryInk)

                    Spacer()

                    Text("\(items.count) \(items.count == 1 ? "proposal" : "proposals")")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }
                .padding(.bottom, 2)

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
        let resolvedTheme = resolvePoliticsTheme(for: proposal)

        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Text(party.shortName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(EditorialTheme.canvas)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(EditorialTheme.ink)
                    .clipShape(Capsule())
                    .fixedSize()

                Text(party.leader)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .lineLimit(1)

                Spacer(minLength: 6)

                HStack(spacing: 5) {
                    Circle()
                        .fill(spectrumColor(for: party.spectrumLabel))
                        .frame(width: 5.5, height: 5.5)
                    Text(shortSpectrumLabel(party.spectrumLabel))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }
                .fixedSize()
            }

            HStack(spacing: 5) {
                if let theme = resolvedTheme {
                    Image(systemName: theme.systemImage)
                        .font(.system(size: 10, weight: .semibold))
                }
                Text((resolvedTheme?.displayName ?? proposal.theme).uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
            }
            .foregroundStyle(EditorialTheme.tertiaryInk)

            Text(proposal.title)
                .font(.system(size: 17.5, weight: .semibold, design: .serif))
                .foregroundStyle(EditorialTheme.ink)
                .lineSpacing(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            Text(proposal.summary)
                .font(EditorialTheme.summaryCopy())
                .foregroundStyle(EditorialTheme.secondaryInk)
                .lineSpacing(2.5)
                .lineLimit(3)
                .multilineTextAlignment(.leading)

            Divider()
                .overlay(EditorialTheme.hairline.opacity(0.75))
                .padding(.top, 1)

            HStack {
                Text("\(proposal.sources.count) sources · Feasibility & Evidence")
                    .font(EditorialTheme.caption())
                    .monospacedDigit()
                    .foregroundStyle(EditorialTheme.tertiaryInk)

                Spacer()

                Image(systemName: "arrow.right")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.secondaryInk)
            }
        }
        .padding(15)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.6)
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
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 56)
        .padding(.horizontal, 24)
    }

    // MARK: - Helpers

    private func matchesSelectedTheme(_ proposal: PolicyProposal) -> Bool {
        guard selectedTheme != .all else { return true }
        return resolvePoliticsTheme(for: proposal) == selectedTheme
    }

    private func resolvePoliticsTheme(for proposal: PolicyProposal) -> PoliticsTheme? {
        if let direct = proposal.politicsTheme {
            return direct
        }
        let normalized = proposal.theme
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        for theme in PoliticsTheme.allCases where theme != .all {
            let normalizedDisplay = theme.displayName
                .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            if normalized == theme.rawValue || normalized == normalizedDisplay {
                return theme
            }
        }

        if normalized.contains("econom") || normalized.contains("fisc") { return .economie }
        if normalized.contains("energ") || normalized.contains("climat") || normalized.contains("ecolog") { return .energie }
        if normalized.contains("social") || normalized.contains("retrait") { return .social }
        if normalized.contains("securit") || normalized.contains("immigr") { return .securite }
        if normalized.contains("europ") || normalized.contains("internation") { return .europe }
        if normalized.contains("sant") || normalized.contains("educat") { return .sante }
        return nil
    }

    private func spectrumColor(for label: String) -> Color {
        let normalized = label.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        if normalized.contains("gauche") { return EditorialTheme.biasLeft }
        if normalized.contains("centre") { return EditorialTheme.biasCenter }
        if normalized.contains("droite") { return EditorialTheme.biasRight }
        return EditorialTheme.secondaryInk
    }

    private func shortSpectrumLabel(_ label: String) -> String {
        let normalized = label.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        if normalized.contains("gauche") { return "Gauche" }
        if normalized.contains("centre") { return "Centre" }
        if normalized.contains("droite") { return "Droite" }
        return label
    }
}
