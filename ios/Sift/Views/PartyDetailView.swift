import SwiftUI

private struct PartyIdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct PartyDetailView: View {
    @EnvironmentObject private var politicsStore: PoliticsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var themeNamespace

    private enum ActiveSheet: Identifiable {
        case safari(URL)
        case feedback

        var id: String {
            switch self {
            case .safari(let url): return "safari-\(url.absoluteString)"
            case .feedback: return "feedback"
            }
        }
    }

    let party: PoliticalParty
    @State private var selectedTheme: PoliticsTheme
    @State private var activeSheet: ActiveSheet?

    init(party: PoliticalParty, initialTheme: PoliticsTheme = .all) {
        self.party = party
        _selectedTheme = State(initialValue: initialTheme)
    }

    private var filteredProposals: [PolicyProposal] {
        guard selectedTheme != .all else { return party.proposals }
        return party.proposals.filter { resolvePoliticsTheme(for: $0) == selectedTheme }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                headerCard
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 16)

                Divider()
                    .overlay(EditorialTheme.hairline)

                themeStrip
                    .padding(.top, 14)
                    .padding(.bottom, 12)

                if filteredProposals.isEmpty {
                    emptyThemeState
                } else {
                    proposalsListSection
                }

                Button {
                    activeSheet = .feedback
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "bubble.left.and.exclamationmark.bubble.right")
                            .font(.system(size: 13))
                        Text("Signaler une erreur ou donner un avis sur \(party.shortName)")
                            .font(EditorialTheme.caption())
                    }
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 32)
        }
        .background(EditorialTheme.canvas.ignoresSafeArea())
        .navigationTitle(party.shortName)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .safari(let url):
                SafariView(url: url, entersReaderIfAvailable: false)
                    .ignoresSafeArea()
            case .feedback:
                FeedbackSheet(context: FeedbackContext(id: party.id, type: "party", title: party.name))
            }
        }
    }

    // MARK: - Header

    private var headerCard: some View {
        let showsDistinctShortName = party.shortName.caseInsensitiveCompare(party.name) != .orderedSame

        return VStack(alignment: .leading, spacing: 10) {
            // Editorial eyebrow bar: spectrum dot + label + count
            HStack(spacing: 6) {
                Circle()
                    .fill(spectrumColor(for: party.spectrumLabel))
                    .frame(width: 6.5, height: 6.5)

                Text(party.spectrumLabel.uppercased())
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.9)
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .lineLimit(1)

                Spacer(minLength: 8)

                MiniHemicyclePictogram(
                    leaning: party.resolvedLeaning,
                    accentColor: spectrumColor(for: party.spectrumLabel),
                    width: 52
                )

                if showsDistinctShortName {
                    Text("·")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(EditorialTheme.tertiaryInk)

                    Text(party.shortName.uppercased())
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }

                Spacer(minLength: 6)

                Text("\(party.proposals.count) mesures")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                    .fixedSize()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(party.name)
                    .font(EditorialTheme.detailHeadline())
                    .foregroundStyle(EditorialTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text(party.leader)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(EditorialTheme.secondaryInk)
            }

            if let url = URL(string: party.officialProgramUrl) {
                Button {
                    activeSheet = .safari(url)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(EditorialTheme.secondaryInk)

                        VStack(alignment: .leading, spacing: 1) {
                            Text("Source du programme officiel")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(EditorialTheme.ink)

                            if let host = cleanHost(for: url) {
                                Text(host)
                                    .font(.system(size: 11, weight: .regular))
                                    .foregroundStyle(EditorialTheme.tertiaryInk)
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: 8)

                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(EditorialTheme.secondaryInk)
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 10)
                    .background(EditorialTheme.elevatedSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                    )
                }
                .buttonStyle(EditorialPressButtonStyle())
                .padding(.top, 4)
            }
        }
    }

    // MARK: - Theme Filter Strip

    private var themeStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(PoliticsTheme.allCases) { theme in
                    let isSelected = selectedTheme == theme
                    let count = proposalCount(for: theme)
                    let isEmpty = theme != .all && count == 0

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

                            if theme != .all {
                                Text("\(count)")
                                    .font(.system(size: 11, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(
                                        isSelected
                                            ? EditorialTheme.canvas.opacity(0.75)
                                            : EditorialTheme.tertiaryInk
                                    )
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(
                            isSelected
                                ? EditorialTheme.canvas
                                : (isEmpty ? EditorialTheme.tertiaryInk : EditorialTheme.secondaryInk)
                        )
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(EditorialTheme.ink)
                                    .matchedGeometryEffect(id: "partyThemePill", in: themeNamespace)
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

    // MARK: - Proposal List

    private var groupedThemeSections: [(theme: PoliticsTheme, proposals: [PolicyProposal])] {
        PoliticsTheme.allCases
            .filter { $0 != .all }
            .compactMap { theme in
                let matches = party.proposals.filter { resolvePoliticsTheme(for: $0) == theme }
                return matches.isEmpty ? nil : (theme: theme, proposals: matches)
            }
    }

    private var uncategorizedProposals: [PolicyProposal] {
        party.proposals.filter { resolvePoliticsTheme(for: $0) == nil }
    }

    private var proposalsListSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            if selectedTheme == .all {
                HStack(alignment: .firstTextBaseline) {
                    Text("TOUTES LES MESURES")
                        .font(EditorialTheme.metaLabel())
                        .tracking(1.2)
                        .foregroundStyle(EditorialTheme.secondaryInk)

                    Spacer()

                    Text("\(party.proposals.count) \(party.proposals.count == 1 ? "mesure" : "mesures")")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }

                ForEach(groupedThemeSections, id: \.theme.id) { section in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            Image(systemName: section.theme.systemImage)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(EditorialTheme.secondaryInk)

                            Text(section.theme.displayName.uppercased())
                                .font(EditorialTheme.metaLabel())
                                .tracking(1.1)
                                .foregroundStyle(EditorialTheme.secondaryInk)

                            Spacer()

                            Text("\(section.proposals.count)")
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(EditorialTheme.elevatedSurface)
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule()
                                        .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                                )
                        }
                        .padding(.top, 4)

                        ForEach(Array(section.proposals.enumerated()), id: \.element.id) { index, proposal in
                            NavigationLink {
                                ProposalDetailView(party: party, proposal: proposal)
                                    .environmentObject(politicsStore)
                            } label: {
                                proposalCard(proposal: proposal, index: index + 1)
                            }
                            .buttonStyle(EditorialPressButtonStyle())
                        }
                    }
                }

                if !uncategorizedProposals.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            Image(systemName: "doc.text")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(EditorialTheme.secondaryInk)

                            Text("AUTRES MESURES")
                                .font(EditorialTheme.metaLabel())
                                .tracking(1.1)
                                .foregroundStyle(EditorialTheme.secondaryInk)

                            Spacer()

                            Text("\(uncategorizedProposals.count)")
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                        }
                        .padding(.top, 4)

                        ForEach(Array(uncategorizedProposals.enumerated()), id: \.element.id) { index, proposal in
                            NavigationLink {
                                ProposalDetailView(party: party, proposal: proposal)
                                    .environmentObject(politicsStore)
                            } label: {
                                proposalCard(proposal: proposal, index: index + 1)
                            }
                            .buttonStyle(EditorialPressButtonStyle())
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(selectedTheme.displayName.uppercased())
                            .font(EditorialTheme.metaLabel())
                            .tracking(1.2)
                            .foregroundStyle(EditorialTheme.secondaryInk)

                        Spacer()

                        Text("\(filteredProposals.count) sur \(party.proposals.count)")
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                    }
                    .padding(.bottom, 2)

                    ForEach(Array(filteredProposals.enumerated()), id: \.element.id) { index, proposal in
                        NavigationLink {
                            ProposalDetailView(party: party, proposal: proposal)
                                .environmentObject(politicsStore)
                        } label: {
                            proposalCard(proposal: proposal, index: index + 1)
                        }
                        .buttonStyle(EditorialPressButtonStyle())
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
    }

    private func proposalCard(proposal: PolicyProposal, index: Int) -> some View {
        let resolvedTheme = resolvePoliticsTheme(for: proposal)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if let theme = resolvedTheme {
                    Image(systemName: theme.systemImage)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }

                Text((resolvedTheme?.displayName ?? proposal.theme).uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.85)
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text(String(format: "%02d", index))
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(EditorialTheme.tertiaryInk.opacity(0.85))
            }

            Text(proposal.title)
                .font(.system(size: 16.5, weight: .semibold, design: .serif))
                .foregroundStyle(EditorialTheme.ink)
                .lineSpacing(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            Text(proposal.summary)
                .font(EditorialTheme.summaryCopy())
                .foregroundStyle(EditorialTheme.secondaryInk)
                .lineSpacing(2.5)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            HStack(spacing: 6) {
                Text("\(proposal.sources.count) \(proposal.sources.count == 1 ? "source" : "sources")")
                    .monospacedDigit()
                Text("·")
                Text("Faisabilité & Preuves")

                Spacer(minLength: 6)

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(EditorialTheme.tertiaryInk)
            .padding(.top, 2)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.65)
        )
        .contentShape(Rectangle())
    }

    private var emptyThemeState: some View {
        VStack(spacing: 12) {
            Text("Aucune mesure phare dans \(selectedTheme.displayName)")
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .foregroundStyle(EditorialTheme.ink)
                .multilineTextAlignment(.center)

            Text("\(party.name) compte \(party.proposals.count) mesures sur d’autres thèmes.")
                .font(EditorialTheme.summaryCopy())
                .foregroundStyle(EditorialTheme.secondaryInk)
                .multilineTextAlignment(.center)

            Button {
                if reduceMotion {
                    selectedTheme = .all
                } else {
                    withAnimation(EditorialMotion.spring) {
                        selectedTheme = .all
                    }
                }
            } label: {
                Text("Afficher toutes les mesures")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.canvas)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(EditorialTheme.ink)
                    .clipShape(Capsule())
            }
            .buttonStyle(EditorialPressButtonStyle())
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .padding(.horizontal, 24)
    }

    // MARK: - Helpers

    private func proposalCount(for theme: PoliticsTheme) -> Int {
        guard theme != .all else { return party.proposals.count }
        return party.proposals.filter { resolvePoliticsTheme(for: $0) == theme }.count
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

    private func cleanHost(for url: URL) -> String? {
        guard let host = url.host else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
