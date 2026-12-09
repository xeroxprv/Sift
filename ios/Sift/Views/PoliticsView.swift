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
    @EnvironmentObject private var store: NewsStore
    @StateObject private var politicsStore = PoliticsStore()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var modeNamespace
    @Namespace private var themeNamespace

    @State private var viewMode: ViewMode = .byParty
    @State private var selectedTheme: PoliticsTheme = .all
    @State private var searchText: String = ""
    @State private var showSavedOnly: Bool = false
    @State private var selectedHemicyclePartyId: String? = nil
    @State private var partyAId: String = ""
    @State private var partyBId: String = ""
    @State private var activeSafariURL: PoliticsIdentifiableURL?
    @State private var showingFeedback = false

    enum ViewMode: String, CaseIterable, Identifiable {
        case byParty = "Par Parti"
        case byTheme = "Par Thème"
        case compare = "Comparer"

        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                        mastheadHeader
                            .padding(.horizontal, 20)
                            .padding(.top, 10)
                            .padding(.bottom, 12)

                        modeToggleBar
                            .padding(.horizontal, 20)
                            .padding(.bottom, 10)

                        HStack(spacing: 8) {
                            politicsSearchBar
                            savedFilterPill
                        }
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

                            switch viewMode {
                            case .byParty:
                                byPartyContent
                            case .byTheme:
                                byThemeContent
                            case .compare:
                                compareContent
                            }

                            Button {
                                showingFeedback = true
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "bubble.left.and.exclamationmark.bubble.right")
                                        .font(.system(size: 13))
                                    Text(store.t("Notice an error or missing study? Send feedback", "Une erreur ou une étude manquante ? Envoyer un retour"))
                                        .font(EditorialTheme.caption())
                                }
                                .foregroundStyle(EditorialTheme.secondaryInk)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 20)
                                .padding(.top, 16)
                            }
                            .buttonStyle(.plain)
                        }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 32)
            }
            .background(EditorialTheme.canvas.ignoresSafeArea())
            .refreshable {
                await politicsStore.refresh()
            }
            .toolbar(.hidden, for: .navigationBar)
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
            .sheet(isPresented: $showingFeedback) {
                FeedbackSheet(context: FeedbackContext(id: "politics", type: "politics", title: "Politique 2027"))
            }
        }
        .environmentObject(politicsStore)
    }

    // MARK: - Thinkers & Economic Research

    private var thinkersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("PENSEURS & RECHERCHE ÉCONOMIQUE")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Spacer()

                Text("\(politicsStore.thinkers.count) \(politicsStore.thinkers.count == 1 ? "DOSSIER" : "DOSSIERS")")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.0)
                    .monospacedDigit()
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(politicsStore.thinkers) { thinker in
                        NavigationLink(value: thinker) {
                            thinkerCard(thinker)
                                .frame(width: 268, alignment: .topLeading)
                        }
                        .buttonStyle(EditorialPressButtonStyle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 2)
            }
        }
        .padding(.bottom, 12)
    }

    private func thinkerCard(_ thinker: ThinkerProfile) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 6) {
                Text(thinker.focusLabel)
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.4)
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .lineLimit(1)

                Spacer(minLength: 6)

                if thinker.videos.first != nil {
                    HStack(spacing: 3.5) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(EditorialTheme.biasRight)
                        Text("INTERVIEW")
                            .font(.system(size: 9, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(EditorialTheme.ink)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(EditorialTheme.canvas)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                    )
                    .fixedSize()
                }
            }

            VStack(alignment: .leading, spacing: 2.5) {
                Text(thinker.name)
                    .font(.system(size: 18, weight: .semibold, design: .serif))
                    .foregroundStyle(EditorialTheme.ink)
                    .lineLimit(1)

                Text(thinker.role)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .lineSpacing(1.5)
                    .lineLimit(2)
                    .frame(height: 33, alignment: .topLeading)
            }

            Text(thinker.bio)
                .font(.system(size: 13))
                .foregroundStyle(EditorialTheme.ink.opacity(0.84))
                .lineSpacing(2.5)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .frame(height: 54, alignment: .topLeading)

            Divider()
                .overlay(EditorialTheme.hairline.opacity(0.8))

            HStack(spacing: 5) {
                Text("\(thinker.coreIdeas.count) idées")
                    .monospacedDigit()
                Text("·")
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                Text("\(thinker.studies.count) études")
                    .monospacedDigit()
                if !thinker.videos.isEmpty {
                    Text("·")
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                    Text("\(thinker.videos.count) vidéo")
                        .monospacedDigit()
                }

                Spacer(minLength: 4)

                HStack(spacing: 3) {
                    Text("Dossier")
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(EditorialTheme.ink)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(EditorialTheme.secondaryInk)
        }
        .padding(14)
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
                Text("FRANCE · PROGRAMMES & FAISABILITÉ")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.4)
                    .foregroundStyle(EditorialTheme.tertiaryInk)

                Text("Politique")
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
                Text("\(politicsStore.parties.count) CANDIDATS")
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

            TextField("Rechercher un candidat ou une mesure…", text: $searchText)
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

    private var savedFilterPill: some View {
        let savedCount = politicsStore.savedProposalIDs.count
        return Button {
            if reduceMotion {
                showSavedOnly.toggle()
            } else {
                withAnimation(EditorialMotion.spring) {
                    showSavedOnly.toggle()
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: showSavedOnly ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 11.5, weight: .semibold))
                Text("Favoris")
                    .font(.system(size: 12.5, weight: showSavedOnly ? .semibold : .medium))
                if savedCount > 0 {
                    Text("\(savedCount)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            showSavedOnly
                                ? EditorialTheme.canvas.opacity(0.2)
                                : EditorialTheme.canvas
                        )
                        .clipShape(Capsule())
                }
            }
            .foregroundStyle(showSavedOnly ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
            .padding(.horizontal, 11)
            .padding(.vertical, 8.5)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(showSavedOnly ? EditorialTheme.ink : EditorialTheme.elevatedSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: showSavedOnly ? 0 : 0.6)
            )
            .fixedSize()
        }
        .buttonStyle(EditorialPressButtonStyle())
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
                if showSavedOnly && !politicsStore.isSaved(proposal) { return false }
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
                if selectedTheme == .all && searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !showSavedOnly && !politicsStore.parties.isEmpty {
                    AssembleeHemicycleCard(
                        parties: politicsStore.parties.sorted { $0.resolvedLeaning < $1.resolvedLeaning },
                        selectedPartyId: $selectedHemicyclePartyId,
                        colorProvider: { party in hemicycleColor(for: party) }
                    )
                    .padding(.bottom, 6)
                }

                HStack(alignment: .firstTextBaseline) {
                    Text(selectedTheme == .all ? "PARTIS & CANDIDATS" : selectedTheme.displayName.uppercased())
                        .font(EditorialTheme.metaLabel())
                        .tracking(1.2)
                        .foregroundStyle(EditorialTheme.secondaryInk)

                    Spacer()

                    Text("\(items.count) \(items.count == 1 ? "programme" : "programmes")")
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

                    Text("\(proposals.count) \(proposals.count == 1 ? "mesure" : "mesures")")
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

                    MiniHemicyclePictogram(
                        leaning: party.resolvedLeaning,
                        accentColor: hemicycleColor(for: party),
                        width: 46
                    )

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

    private func matchesProposalFilters(_ proposal: PolicyProposal, party: PoliticalParty) -> Bool {
        guard matchesSelectedTheme(proposal) else { return false }
        if showSavedOnly && !politicsStore.isSaved(proposal) { return false }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return true }
        return party.name.lowercased().contains(q)
            || party.shortName.lowercased().contains(q)
            || party.leader.lowercased().contains(q)
            || proposal.title.lowercased().contains(q)
            || proposal.summary.lowercased().contains(q)
            || proposal.theme.lowercased().contains(q)
    }

    private var filteredThemeProposals: [(party: PoliticalParty, proposal: PolicyProposal)] {
        politicsStore.parties.flatMap { party in
            party.proposals.compactMap { proposal in
                matchesProposalFilters(proposal, party: party) ? (party: party, proposal: proposal) : nil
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

                    Text("\(items.count) \(items.count == 1 ? "mesure" : "mesures")")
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
                    .overlay(alignment: .topTrailing) {
                        bookmarkButton(for: entry.proposal)
                            .padding(.top, 13)
                            .padding(.trailing, 13)
                    }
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
                .padding(.trailing, 28)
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
                Text("\(proposal.sources.count) sources · Faisabilité & Preuves")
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

    // MARK: - Compare

    private var resolvedPartyA: PoliticalParty? {
        if let selected = politicsStore.parties.first(where: { $0.id == partyAId }) {
            return selected
        }
        return politicsStore.parties.first(where: {
            $0.shortName.caseInsensitiveCompare("LFI") == .orderedSame
                || $0.id.lowercased().contains("lfi")
        }) ?? politicsStore.parties.first
    }

    private var resolvedPartyB: PoliticalParty? {
        if let selected = politicsStore.parties.first(where: { $0.id == partyBId }) {
            return selected
        }
        return politicsStore.parties.first(where: {
            $0.shortName.caseInsensitiveCompare("RN") == .orderedSame
                || $0.id.lowercased().contains("rn")
        }) ?? politicsStore.parties.last
    }

    private var compareThemes: [PoliticsTheme] {
        if selectedTheme != .all {
            return [selectedTheme]
        }
        return PoliticsTheme.allCases.filter { $0 != .all }
    }

    @ViewBuilder
    private var compareContent: some View {
        if let partyA = resolvedPartyA, let partyB = resolvedPartyB {
            let themeSections = compareThemes.compactMap { theme -> (theme: PoliticsTheme, a: [PolicyProposal], b: [PolicyProposal])? in
                let aProps = partyA.proposals.filter {
                    resolvePoliticsTheme(for: $0) == theme && matchesProposalFilters($0, party: partyA)
                }
                let bProps = partyB.proposals.filter {
                    resolvePoliticsTheme(for: $0) == theme && matchesProposalFilters($0, party: partyB)
                }
                guard !aProps.isEmpty || !bProps.isEmpty else { return nil }
                return (theme: theme, a: aProps, b: bProps)
            }

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    comparePartyPicker(label: "PARTY A", selected: partyA) { chosen in
                        partyAId = chosen.id
                    }

                    Button {
                        let currentA = partyA.id
                        let currentB = partyB.id
                        partyAId = currentB
                        partyBId = currentA
                    } label: {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(EditorialTheme.secondaryInk)
                            .frame(width: 28, height: 28)
                            .background(EditorialTheme.elevatedSurface)
                            .clipShape(Circle())
                            .overlay(
                                Circle()
                                    .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                            )
                    }
                    .buttonStyle(EditorialPressButtonStyle())

                    comparePartyPicker(label: "PARTY B", selected: partyB) { chosen in
                        partyBId = chosen.id
                    }
                }

                if themeSections.isEmpty {
                    noMatchingProposalsState
                } else {
                    ForEach(themeSections, id: \.theme.id) { section in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: section.theme.systemImage)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                                Text(section.theme.displayName.uppercased())
                                    .font(EditorialTheme.metaLabel())
                                    .tracking(1.1)
                                    .foregroundStyle(EditorialTheme.secondaryInk)

                                Spacer()

                                Text("\(partyA.shortName) \(section.a.count) · \(partyB.shortName) \(section.b.count)")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(EditorialTheme.tertiaryInk)
                            }

                            HStack(alignment: .top, spacing: 10) {
                                compareColumn(party: partyA, proposals: section.a)
                                    .frame(maxWidth: .infinity, alignment: .topLeading)

                                compareColumn(party: partyB, proposals: section.b)
                                    .frame(maxWidth: .infinity, alignment: .topLeading)
                            }
                        }
                        .padding(.top, 2)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
        } else {
            emptyState
        }
    }

    private func comparePartyPicker(
        label: String,
        selected: PoliticalParty,
        onSelect: @escaping (PoliticalParty) -> Void
    ) -> some View {
        Menu {
            ForEach(politicsStore.parties) { party in
                Button {
                    onSelect(party)
                } label: {
                    if party.id == selected.id {
                        Label("\(party.shortName) · \(party.leader)", systemImage: "checkmark")
                    } else {
                        Text("\(party.shortName) · \(party.leader)")
                    }
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(spectrumColor(for: selected.spectrumLabel))
                        .frame(width: 5.5, height: 5.5)
                    Text(label)
                        .font(.system(size: 9.5, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                    Spacer(minLength: 2)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }

                Text(selected.shortName)
                    .font(.system(size: 15, weight: .semibold, design: .serif))
                    .foregroundStyle(EditorialTheme.ink)
                    .lineLimit(1)

                Text(selected.leader)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(EditorialTheme.elevatedSurface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.6)
            )
        }
        .buttonStyle(EditorialPressButtonStyle())
    }

    @ViewBuilder
    private func compareColumn(party: PoliticalParty, proposals: [PolicyProposal]) -> some View {
        if proposals.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(party.shortName)
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                Text("No proposal in this filter")
                    .font(.system(size: 12))
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                    .multilineTextAlignment(.leading)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(EditorialTheme.elevatedSurface.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(EditorialTheme.hairline.opacity(0.6), style: StrokeStyle(lineWidth: 0.6, dash: [3, 3]))
            )
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(proposals) { proposal in
                    NavigationLink(value: ProposalRoute(party: party, proposal: proposal)) {
                        compareProposalCard(party: party, proposal: proposal)
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                    .overlay(alignment: .topTrailing) {
                        bookmarkButton(for: proposal)
                            .padding(.top, 9)
                            .padding(.trailing, 9)
                    }
                }
            }
        }
    }

    private func compareProposalCard(party: PoliticalParty, proposal: PolicyProposal) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Circle()
                    .fill(spectrumColor(for: party.spectrumLabel))
                    .frame(width: 5, height: 5)
                Text(party.shortName)
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(EditorialTheme.secondaryInk)
                Spacer(minLength: 20)
            }

            Text(proposal.title)
                .font(.system(size: 14, weight: .semibold, design: .serif))
                .foregroundStyle(EditorialTheme.ink)
                .lineSpacing(1.5)
                .multilineTextAlignment(.leading)

            Text(proposal.summary)
                .font(.system(size: 11.5))
                .foregroundStyle(EditorialTheme.secondaryInk)
                .lineSpacing(1.5)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            VStack(alignment: .leading, spacing: 4) {
                compactFeasibilityBadge(
                    icon: "eurosign.circle",
                    text: proposal.feasibility.budget
                )
                compactFeasibilityBadge(
                    icon: "globe.europe.africa",
                    text: proposal.feasibility.legalAndEU
                )
            }
            .padding(.top, 2)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.6)
        )
    }

    private func compactFeasibilityBadge(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(EditorialTheme.secondaryInk)
            Text(text)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(EditorialTheme.secondaryInk)
                .lineLimit(1)
        }
        .padding(.horizontal, 6.5)
        .padding(.vertical, 3.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EditorialTheme.canvas)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(EditorialTheme.hairline.opacity(0.8), lineWidth: 0.5)
        )
    }

    private func bookmarkButton(for proposal: PolicyProposal) -> some View {
        let saved = politicsStore.isSaved(proposal)
        return Button {
            politicsStore.toggleSaved(proposal)
        } label: {
            Image(systemName: saved ? "bookmark.fill" : "bookmark")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(saved ? EditorialTheme.biasRight : EditorialTheme.tertiaryInk)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(saved ? "Remove saved proposal" : "Save proposal")
    }

    // MARK: - Empty States

    private var emptyState: some View {
        VStack(spacing: 10) {
            Text("Aucun programme chargé pour le moment")
                .font(EditorialTheme.cardHeadline())
                .foregroundStyle(EditorialTheme.ink)
            Text("Tirez vers le bas pour actualiser.")
                .font(EditorialTheme.summaryCopy())
                .foregroundStyle(EditorialTheme.secondaryInk)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 64)
    }

    private var noMatchingProposalsState: some View {
        VStack(spacing: 10) {
            Text(showSavedOnly ? "Aucune mesure enregistrée" : "Aucune mesure dans ce thème")
                .font(EditorialTheme.cardHeadline())
                .foregroundStyle(EditorialTheme.ink)
            Text(
                showSavedOnly
                    ? "Touchez l’icône marque-page sur une mesure pour la retrouver ici."
                    : "Sélectionnez un autre thème ci-dessus pour afficher les mesures."
            )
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
        proposal.politicsTheme
    }

    private func spectrumColor(for label: String) -> Color {
        let normalized = label.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        if normalized.contains("extreme gauche") { return Color(red: 0.66, green: 0.13, blue: 0.18) }
        if normalized.contains("gauche radicale") { return Color(red: 0.78, green: 0.16, blue: 0.25) }
        if normalized.contains("ecologiste") { return Color(red: 0.21, green: 0.56, blue: 0.38) }
        if normalized.contains("centre gauche") { return Color(red: 0.85, green: 0.42, blue: 0.54) }
        if normalized.contains("gauche") { return EditorialTheme.biasLeft }
        if normalized.contains("centre droit") { return Color(red: 0.30, green: 0.51, blue: 0.72) }
        if normalized.contains("centre") { return EditorialTheme.biasCenter }
        if normalized.contains("droite souverainiste") { return Color(red: 0.14, green: 0.27, blue: 0.49) }
        if normalized.contains("droite radicale") { return Color(red: 0.12, green: 0.23, blue: 0.43) }
        if normalized.contains("extreme droite") { return Color(red: 0.09, green: 0.19, blue: 0.33) }
        if normalized.contains("droite") { return EditorialTheme.biasRight }
        return EditorialTheme.secondaryInk
    }

    private func hemicycleColor(for party: PoliticalParty) -> Color {
        switch party.id {
        case "arthaud": return Color(red: 0.66, green: 0.13, blue: 0.18)
        case "melenchon": return Color(red: 0.78, green: 0.16, blue: 0.25)
        case "roussel": return Color(red: 0.85, green: 0.27, blue: 0.33)
        case "tondelier": return Color(red: 0.21, green: 0.56, blue: 0.38)
        case "glucksmann", "cazeneuve": return Color(red: 0.85, green: 0.42, blue: 0.54)
        case "attal": return Color(red: 0.42, green: 0.36, blue: 0.65)
        case "villepin": return Color(red: 94.0 / 255.0, green: 106.0 / 255.0, blue: 158.0 / 255.0)
        case "philippe": return Color(red: 0.30, green: 0.51, blue: 0.72)
        case "retailleau", "bertrand": return Color(red: 0.16, green: 0.35, blue: 0.60)
        case "lisnard": return Color(red: 34.0 / 255.0, green: 74.0 / 255.0, blue: 130.0 / 255.0)
        case "dupont-aignan": return Color(red: 24.0 / 255.0, green: 49.0 / 255.0, blue: 83.0 / 255.0)
        case "le-pen": return Color(red: 0.11, green: 0.22, blue: 0.39)
        case "zemmour": return Color(red: 0.07, green: 0.14, blue: 0.26)
        default: return spectrumColor(for: party.spectrumLabel)
        }
    }

    private func shortSpectrumLabel(_ label: String) -> String {
        let normalized = label.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        if normalized.contains("extreme gauche") { return "Ext. gauche" }
        if normalized.contains("gauche radicale") { return "G. radicale" }
        if normalized.contains("ecologiste") { return "Écologiste" }
        if normalized.contains("centre gauche") { return "C. gauche" }
        if normalized.contains("gauche") { return "Gauche" }
        if normalized.contains("centre droit") { return "C. droit" }
        if normalized.contains("centre") { return "Centre" }
        if normalized.contains("droite souverainiste") { return "D. souverain." }
        if normalized.contains("droite radicale") { return "D. radicale" }
        if normalized.contains("extreme droite") { return "Ext. droite" }
        if normalized.contains("droite") { return "Droite" }
        return label
    }
}

struct MiniHemicyclePictogram: View {
    let leaning: Double
    let accentColor: Color
    var width: CGFloat = 46

    var body: some View {
        let centerX = width / 2
        let outerR = width / 2 - 3
        let height = round(outerR + 8)
        let baseY = height - 3
        let targetDeg = 180.0 - (leaning + 100.0) / 200.0 * 180.0
        let dotRadius = max(1.35, width * 0.022)

        Canvas { context, _ in
            // Baseline + center podium tick (matching Votons 2027)
            var baseline = Path()
            baseline.move(to: CGPoint(x: centerX - outerR - 1, y: baseY + 0.5))
            baseline.addLine(to: CGPoint(x: centerX + outerR + 1, y: baseY + 0.5))
            context.stroke(baseline, with: .color(EditorialTheme.hairline), lineWidth: 0.75)

            let podium = Path(roundedRect: CGRect(x: centerX - 3, y: baseY - 1, width: 6, height: 1.5), cornerRadius: 0.75)
            context.fill(podium, with: .color(EditorialTheme.hairline))

            for row in 0..<4 {
                let r = outerR * (0.42 + 0.58 * Double(row) / 3.0)
                let seats = 11 + 4 * row
                for i in 0..<seats {
                    let deg = 180.0 - Double(i) / Double(seats - 1) * 180.0
                    let rad = deg * .pi / 180.0
                    let x = centerX + r * cos(rad)
                    let y = baseY - r * sin(rad)
                    let inGroup = abs(deg - targetDeg) <= 16.0
                    let dotRect = CGRect(x: x - dotRadius, y: y - dotRadius, width: dotRadius * 2, height: dotRadius * 2)
                    context.fill(
                        Path(ellipseIn: dotRect),
                        with: .color(inGroup ? accentColor : EditorialTheme.tertiaryInk.opacity(0.28))
                    )
                }
            }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }
}

private struct AssembleeHemicycleCard: View {
    let parties: [PoliticalParty]
    @Binding var selectedPartyId: String?
    let colorProvider: (PoliticalParty) -> Color
    @State private var showingPlacementMethodology = false

    private var selectedParty: PoliticalParty? {
        guard let selectedPartyId else { return nil }
        return parties.first(where: { $0.id == selectedPartyId })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 6) {
                Text("HÉMICYCLE · ASSEMBLÉE NATIONALE")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.1)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Spacer()

                Button {
                    showingPlacementMethodology = true
                } label: {
                    HStack(spacing: 4) {
                        Text("Votons 2027 · Hémicycle")
                            .font(.system(size: 10.5, weight: .medium))
                        Image(systemName: "info.circle")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .contentShape(Rectangle())
                }
                .buttonStyle(EditorialPressButtonStyle())
                .accessibilityLabel("Méthodologie de placement des partis")
            }

            GeometryReader { geo in
                let width = geo.size.width
                let height = geo.size.height
                let center = CGPoint(x: width / 2, y: height - 10)
                let outerRadius = min(width * 0.48, height - 14)
                let innerRadius = outerRadius * 0.36
                let rowCount = 5
                let rowGap: CGFloat = 2.5
                let ringThickness = (outerRadius - innerRadius - CGFloat(rowCount - 1) * rowGap) / CGFloat(rowCount)
                let count = max(1, parties.count)
                let centerAisleDeg = 3.0
                let sectorGapDeg = 1.6
                let usableDeg = 180.0 - centerAisleDeg - Double(max(0, count - 2)) * sectorGapDeg
                let sectorDeg = usableDeg / Double(count)

                ZStack {
                    Canvas { context, _ in
                        for (index, party) in parties.enumerated() {
                            let isSelected = selectedPartyId == nil || selectedPartyId == party.id
                            let baseColor = colorProvider(party).opacity(isSelected ? 0.92 : 0.28)
                            let aisleOffset = index >= count / 2 ? centerAisleDeg : 0.0
                            let startDeg = 180.0 - (Double(index) * (sectorDeg + sectorGapDeg) + aisleOffset)
                            let endDeg = startDeg - sectorDeg

                            for row in 0..<rowCount {
                                let r0 = innerRadius + CGFloat(row) * (ringThickness + rowGap)
                                let r1 = r0 + ringThickness
                                var path = Path()
                                path.addArc(
                                    center: center,
                                    radius: r1,
                                    startAngle: .degrees(-startDeg),
                                    endAngle: .degrees(-endDeg),
                                    clockwise: false
                                )
                                path.addArc(
                                    center: center,
                                    radius: r0,
                                    startAngle: .degrees(-endDeg),
                                    endAngle: .degrees(-startDeg),
                                    clockwise: true
                                )
                                path.closeSubpath()
                                context.fill(path, with: .color(baseColor))
                            }
                        }

                        // Simplified Perchoir silhouette at bottom center
                        let perchoirW = innerRadius * 0.72
                        let perchoirH: CGFloat = 14
                        let perchoirRect = CGRect(
                            x: center.x - perchoirW / 2,
                            y: center.y - perchoirH + 4,
                            width: perchoirW,
                            height: perchoirH
                        )
                        let perchoirPath = Path(roundedRect: perchoirRect, cornerRadius: 4)
                        context.stroke(perchoirPath, with: .color(EditorialTheme.tertiaryInk.opacity(0.45)), lineWidth: 1)
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        SpatialTapGesture()
                            .onEnded { value in
                                let dx = value.location.x - center.x
                                let dy = center.y - value.location.y
                                let dist = hypot(dx, dy)
                                guard dist >= innerRadius * 0.75, dist <= outerRadius * 1.1 else {
                                    withAnimation(.easeInOut(duration: 0.18)) {
                                        selectedPartyId = nil
                                    }
                                    return
                                }
                                let angleDeg = atan2(dy, dx) * 180.0 / .pi
                                let clamped = max(0.0, min(180.0, angleDeg))
                                let fromLeft = 180.0 - clamped
                                let step = 180.0 / Double(count)
                                let idx = min(count - 1, max(0, Int(fromLeft / step)))
                                let tappedId = parties[idx].id
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    selectedPartyId = (selectedPartyId == tappedId) ? nil : tappedId
                                }
                            }
                    )

                    // Left / Center / Right micro-labels
                    HStack {
                        Text("EXG · GAUCHE")
                        Spacer()
                        Text("CENTRE")
                        Spacer()
                        Text("DROITE · EXD")
                    }
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
            .frame(height: 158)

            if let party = selectedParty {
                HStack(spacing: 10) {
                    Circle()
                        .fill(colorProvider(party))
                        .frame(width: 9, height: 9)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(party.shortName)
                                .font(.system(size: 14, weight: .semibold, design: .serif))
                                .foregroundStyle(EditorialTheme.ink)
                            Text("· \(party.spectrumLabel)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(EditorialTheme.secondaryInk)
                        }
                        Text(party.leader)
                            .font(.system(size: 11.5))
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                    }

                    Spacer()

                    NavigationLink(value: party) {
                        Text("Programme →")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(EditorialTheme.canvas)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(EditorialTheme.ink)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                }
                .padding(10)
                .background(EditorialTheme.canvas)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            } else {
                Text("Touchez un secteur de l’hémicycle pour explorer un groupe.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .padding(14)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.6)
        )
        .sheet(isPresented: $showingPlacementMethodology) {
            PartyPlacementMethodologySheet(parties: parties, colorProvider: colorProvider)
        }
    }
}

private struct PartyPlacementMethodologySheet: View {
    @Environment(\.dismiss) private var dismiss
    let parties: [PoliticalParty]
    let colorProvider: (PoliticalParty) -> Color

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("MÉTHODOLOGIE · HÉMICYCLE")
                            .font(EditorialTheme.metaLabel())
                            .tracking(1.3)
                            .foregroundStyle(EditorialTheme.secondaryInk)

                        Text("Comment les partis sont classés")
                            .font(.system(size: 24, weight: .bold, design: .serif))
                            .foregroundStyle(EditorialTheme.ink)
                    }

                    methodologyBlock(
                        kicker: "1. NOMENCLATURE EXACTE · VOTONS 2027",
                        title: "Classification officielle des candidats",
                        body: "Chaque candidat reprend la classification exacte publiée sur votons-2027.fr/candidats : Extrême gauche (LO, LFI), Gauche radicale (PCF), Écologiste (EELV), Centre gauche (Place publique, La Convention), Centre (La France humaniste, Renaissance), Centre droit (Horizons), Droite (Nous France, LR, Nouvelle Énergie), Droite souverainiste (DLF) et Extrême droite (RN, Reconquête)."
                    )

                    methodologyBlock(
                        kicker: "2. ORDRE DANS L’HÉMICYCLE",
                        title: "Placement gauche → droite",
                        body: "Les 15 groupes sont disposés de gauche à droite sur l’hémicycle de l’Assemblée nationale selon cette nomenclature, avec l’allée centrale entre les blocs de gauche/écologistes et le bloc central/droite."
                    )

                    VStack(alignment: .leading, spacing: 10) {
                        Text("GRILLE COMPLÈTE DES 15 GROUPES")
                            .font(.system(size: 10.5, weight: .bold))
                            .tracking(0.9)
                            .foregroundStyle(EditorialTheme.tertiaryInk)

                        VStack(spacing: 0) {
                            ForEach(Array(parties.enumerated()), id: \.element.id) { idx, party in
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(colorProvider(party))
                                        .frame(width: 8, height: 8)
                                    Text(party.shortName)
                                        .font(.system(size: 13.5, weight: .semibold, design: .serif))
                                        .foregroundStyle(EditorialTheme.ink)
                                    Text(party.leader)
                                        .font(.system(size: 12))
                                        .foregroundStyle(EditorialTheme.secondaryInk)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(party.spectrumLabel)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(EditorialTheme.ink)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)

                                if idx < parties.count - 1 {
                                    Divider()
                                        .overlay(EditorialTheme.hairline)
                                }
                            }
                        }
                        .background(EditorialTheme.elevatedSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                        )
                    }
                }
                .padding(20)
            }
            .background(EditorialTheme.canvas.ignoresSafeArea())
            .navigationTitle("Placement des partis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer") {
                        dismiss()
                    }
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)
                }
            }
        }
    }

    private func methodologyBlock(kicker: String, title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(kicker)
                .font(.system(size: 10, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(EditorialTheme.tertiaryInk)
            Text(title)
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .foregroundStyle(EditorialTheme.ink)
            Text(body)
                .font(.system(size: 13.5))
                .foregroundStyle(EditorialTheme.secondaryInk)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.6)
        )
    }
}
