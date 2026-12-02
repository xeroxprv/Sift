import SwiftUI

private struct PartyIdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct PartyDetailView: View {
    @EnvironmentObject private var politicsStore: PoliticsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var themeNamespace

    let party: PoliticalParty
    @State private var selectedTheme: PoliticsTheme
    @State private var activeSafariURL: PartyIdentifiableURL?

    init(party: PoliticalParty, initialTheme: PoliticsTheme = .all) {
        self.party = party
        _selectedTheme = State(initialValue: initialTheme)
    }

    private var filteredProposals: [PolicyProposal] {
        guard selectedTheme != .all else { return party.proposals }
        return party.proposals.filter { $0.politicsTheme == selectedTheme }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerCard

                themeStrip

                if filteredProposals.isEmpty {
                    Text("No flagship proposals in this theme for \(party.shortName).")
                        .font(EditorialTheme.caption())
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 20)
                } else {
                    VStack(spacing: 10) {
                        ForEach(filteredProposals) { proposal in
                            NavigationLink {
                                ProposalDetailView(party: party, proposal: proposal)
                                    .environmentObject(politicsStore)
                            } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(proposal.theme.uppercased())
                                            .font(.system(size: 10, weight: .semibold))
                                            .tracking(0.8)
                                            .foregroundStyle(EditorialTheme.tertiaryInk)

                                        Text(proposal.title)
                                            .font(.system(size: 15.5, weight: .semibold, design: .serif))
                                            .foregroundStyle(EditorialTheme.ink)
                                            .multilineTextAlignment(.leading)

                                        Text(proposal.summary)
                                            .font(.system(size: 13))
                                            .foregroundStyle(EditorialTheme.secondaryInk)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                    }

                                    Spacer(minLength: 6)

                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(EditorialTheme.tertiaryInk)
                                        .padding(.top, 4)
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
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(EditorialTheme.canvas.ignoresSafeArea())
        .navigationTitle(party.shortName)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $activeSafariURL) { item in
            SafariView(url: item.url, entersReaderIfAvailable: false)
                .ignoresSafeArea()
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(party.name)
                        .font(EditorialTheme.detailHeadline())
                        .foregroundStyle(EditorialTheme.ink)
                    Text(party.leader)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(EditorialTheme.secondaryInk)
                }
                Spacer()
                Text(party.spectrumLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(EditorialTheme.elevatedSurface)
                    .overlay(Capsule().stroke(EditorialTheme.hairline, lineWidth: 0.75))
                    .clipShape(Capsule())
            }

            if let url = URL(string: party.officialProgramUrl) {
                Button {
                    activeSafariURL = PartyIdentifiableURL(url: url)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.text")
                        Text("Full Program on Votons 2027")
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(EditorialTheme.elevatedSurface)
                    .overlay(Capsule().stroke(EditorialTheme.hairline, lineWidth: 0.75))
                    .clipShape(Capsule())
                }
                .buttonStyle(EditorialPressButtonStyle())
            }
        }
        .padding(.horizontal, 20)
    }

    private var themeStrip: some View {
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
                        Text(theme.displayName)
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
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
                                Capsule().stroke(EditorialTheme.hairline, lineWidth: isSelected ? 0 : 0.6)
                            )
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                }
            }
            .padding(.horizontal, 20)
        }
    }
}
