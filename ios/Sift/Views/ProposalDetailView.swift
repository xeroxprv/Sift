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

private enum FeasibilitySignal {
    case favorable
    case moderate
    case complex

    var dotColor: Color {
        switch self {
        case .favorable: return Color(red: 0.24, green: 0.52, blue: 0.38)
        case .moderate: return Color(red: 0.76, green: 0.53, blue: 0.18)
        case .complex: return EditorialTheme.biasRight
        }
    }
}

private struct FeasibilityPillMetric {
    let title: String
    let statusLabel: String
    let signal: FeasibilitySignal
}

struct ProposalDetailView: View {
    @EnvironmentObject private var politicsStore: PoliticsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
    let proposal: PolicyProposal

    @State private var activeSheet: ActiveSheet?
    @State private var liveStudies: [PolicySource] = []
    @State private var isLoadingLiveStudies = false
    @State private var hasCheckedLiveStudies = false

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 22) {
                    headerSection

                    sectionDivider

                    feasibilitySection

                    sectionDivider

                    if let analysis = proposal.academicAnalysis {
                        academicAnalysisSection(analysis)
                    } else {
                        evidenceSection
                    }

                    sectionDivider

                    liveStudiesSection

                    sectionDivider

                    Button {
                        activeSheet = .feedback
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "bubble.left.and.exclamationmark.bubble.right")
                                .font(.system(size: 13))
                            Text("Signaler une erreur ou donner un avis sur cette mesure")
                                .font(EditorialTheme.caption())
                        }
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 36)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(EditorialTheme.canvas.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    politicsStore.toggleSaved(proposal)
                } label: {
                    Image(systemName: politicsStore.isSaved(proposal) ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 15))
                        .foregroundStyle(EditorialTheme.ink)
                }
                .accessibilityLabel(politicsStore.isSaved(proposal) ? "Remove bookmark" : "Save proposal")
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .safari(let url):
                SafariView(url: url, entersReaderIfAvailable: false)
                    .ignoresSafeArea()
            case .feedback:
                FeedbackSheet(context: FeedbackContext(id: proposal.id, type: "proposal", title: "\(party.shortName): \(proposal.title)"))
            }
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
                Text("Dirigeant · \(party.leader)")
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
                    activeSheet = .safari(url)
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
                            Text("Source du programme officiel")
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
            ("scale.3d", "Cadre Légal & UE", proposal.feasibility.legalAndEU),
            ("calendar", "Horizon / Délai", proposal.feasibility.timeline),
            ("wrench.and.screwdriver", "Réalité concrète", proposal.feasibility.concreteReality)
        ].filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "checklist")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                Text("FAISABILITÉ CONCRÈTE")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)
            }

            feasibilityScorecard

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

    private var feasibilityScorecard: some View {
        let pills = [
            budgetPillMetric(from: proposal.feasibility.budget),
            legalPillMetric(from: proposal.feasibility.legalAndEU),
            timelinePillMetric(from: proposal.feasibility.timeline)
        ]

        return HStack(alignment: .top, spacing: 8) {
            ForEach(Array(pills.enumerated()), id: \.offset) { _, pill in
                VStack(alignment: .leading, spacing: 5) {
                    Text(pill.title)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    HStack(spacing: 5) {
                        Circle()
                            .fill(pill.signal.dotColor)
                            .frame(width: 7, height: 7)

                        Text(pill.statusLabel)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(EditorialTheme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(EditorialTheme.elevatedSurface)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                )
            }
        }
    }

    private func normalizedFeasibilityText(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
    }

    private func containsAny(_ text: String, keywords: [String]) -> Bool {
        keywords.contains { text.contains($0) }
    }

    private func budgetPillMetric(from raw: String) -> FeasibilityPillMetric {
        let text = normalizedFeasibilityText(raw)
        let title = "Budget / Impact"
        guard !text.isEmpty else {
            return FeasibilityPillMetric(title: title, statusLabel: "Non précisé", signal: .moderate)
        }

        let favorableKeywords = [
            "n'induit pas de cout", "sans cout", "faible cout", "cout limite",
            "impact budgetaire direct pour l'etat est limite", "budgetaire limite",
            "autofinance", "recettes nettes", "neutre", "economies"
        ]
        let moderateKeywords = ["a chiffrer", "selon l'arbitrage", "redeploy", "redeploiement"]
        let complexKeywords = [
            "dizaines de milliards", "centaines de milliards", "milliards",
            "cout eleve", "lourd", "deficit", "pression sur les notations", "endettement"
        ]

        if containsAny(text, keywords: favorableKeywords) {
            return FeasibilityPillMetric(title: title, statusLabel: "Maîtrisé", signal: .favorable)
        }
        if containsAny(text, keywords: moderateKeywords) {
            return FeasibilityPillMetric(title: title, statusLabel: "À chiffrer", signal: .moderate)
        }
        if containsAny(text, keywords: complexKeywords) {
            return FeasibilityPillMetric(title: title, statusLabel: "Élevé", signal: .complex)
        }
        return FeasibilityPillMetric(title: title, statusLabel: "Modéré", signal: .moderate)
    }

    private func legalPillMetric(from raw: String) -> FeasibilityPillMetric {
        let text = normalizedFeasibilityText(raw)
        let title = "Cadre Légal & UE"
        guard !text.isEmpty else {
            return FeasibilityPillMetric(title: title, statusLabel: "Non précisé", signal: .moderate)
        }

        let complexKeywords = [
            "se heurte", "contraire", "incompatible", "unanimite",
            "modification des traites", "revision constitutionnelle", "referendum",
            "contentieux", "infraction", "interdisant", "blocage", "derogation",
            "remise en cause"
        ]
        let favorableKeywords = [
            "totalement conforme", "conforme au droit", "compatible",
            "s'inscrit dans le cadre", "competence exclusive", "competence nationale",
            "souverainete", "sans contrariete", "aucun obstacle"
        ]

        if containsAny(text, keywords: complexKeywords) {
            return FeasibilityPillMetric(title: title, statusLabel: "Complexe", signal: .complex)
        }
        if containsAny(text, keywords: favorableKeywords) {
            return FeasibilityPillMetric(title: title, statusLabel: "Compatible", signal: .favorable)
        }
        return FeasibilityPillMetric(title: title, statusLabel: "Conditionnel", signal: .moderate)
    }

    private func timelinePillMetric(from raw: String) -> FeasibilityPillMetric {
        let text = normalizedFeasibilityText(raw)
        let title = "Horizon / Délai"
        guard !text.isEmpty else {
            return FeasibilityPillMetric(title: title, statusLabel: "Non précisé", signal: .moderate)
        }

        let favorableKeywords = [
            "immediat", "premiers mois", "premiere annee", "100 jours",
            "rapide", "court terme", "6 mois", "12 mois", "des l'adoption"
        ]
        let complexKeywords = [
            "long terme", "2030", "2032", "2035", "2040", "2050",
            "pluriannuel", "decennie", "plusieurs mandats", "ratification"
        ]

        if containsAny(text, keywords: favorableKeywords) {
            return FeasibilityPillMetric(title: title, statusLabel: "Court terme", signal: .favorable)
        }
        if containsAny(text, keywords: complexKeywords) {
            return FeasibilityPillMetric(title: title, statusLabel: "Long terme", signal: .complex)
        }
        return FeasibilityPillMetric(title: title, statusLabel: "Moyen terme", signal: .moderate)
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
                    academicBlockCard(
                        title: block.kind.label,
                        icon: block.kind.icon,
                        accentColor: block.kind.accentColor,
                        text: block.text
                    )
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

    // MARK: - Academic & Normative Analysis

    private func academicAnalysisSection(_ analysis: AcademicAnalysis) -> some View {
        let authorsText = analysis.authorsAndThinkers.trimmingCharacters(in: .whitespacesAndNewlines)
        let empiricalText = analysis.empiricalStudies.trimmingCharacters(in: .whitespacesAndNewlines)
        let normativeText = analysis.normativeAssessment.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedVerdict = analysis.normativeVerdict.trimmingCharacters(in: .whitespacesAndNewlines)

        let rawSupporting = proposal.supportingEvidence?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rawContradicting = proposal.contradictingEvidence?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let extraSupporting = isTextCovered(rawSupporting, by: empiricalText) ? "" : rawSupporting
        let extraContradicting = (isTextCovered(rawContradicting, by: empiricalText) || isTextCovered(rawContradicting, by: extraSupporting))
            ? ""
            : rawContradicting

        var blocks: [(title: String, icon: String, accentColor: Color, text: String)] = []
        if !authorsText.isEmpty {
            blocks.append((
                "Auteurs & Penseurs",
                "quote.bubble",
                EditorialTheme.biasCenter,
                authorsText
            ))
        }
        if !empiricalText.isEmpty {
            blocks.append((
                "Études & Données Empiriques",
                "chart.bar.doc.horizontal",
                EditorialTheme.biasLeft,
                empiricalText
            ))
        }
        if !extraSupporting.isEmpty {
            blocks.append((
                EvidenceBlockKind.supporting.label,
                EvidenceBlockKind.supporting.icon,
                EvidenceBlockKind.supporting.accentColor,
                extraSupporting
            ))
        }
        if !extraContradicting.isEmpty {
            blocks.append((
                EvidenceBlockKind.contradicting.label,
                EvidenceBlockKind.contradicting.icon,
                EvidenceBlockKind.contradicting.accentColor,
                extraContradicting
            ))
        }
        if !normativeText.isEmpty {
            blocks.append((
                "Évaluation Normative (Effets & Moralité)",
                "scale.3d",
                verdictAccentColor(for: analysis.normativeVerdict),
                normativeText
            ))
        }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "graduationcap")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Text("ANALYSE ACADÉMIQUE & NORMATIVE")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Spacer(minLength: 6)

                if !trimmedVerdict.isEmpty {
                    normativeVerdictPill(trimmedVerdict)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    academicBlockCard(
                        title: block.title,
                        icon: block.icon,
                        accentColor: block.accentColor,
                        text: block.text
                    )
                }
            }

            if !proposal.sources.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("ÉTUDES & SOURCES CITÉES")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(1.0)
                            .foregroundStyle(EditorialTheme.tertiaryInk)

                        Spacer(minLength: 6)

                        Text("\(proposal.sources.count) \(proposal.sources.count == 1 ? "source" : "sources")")
                            .font(EditorialTheme.caption())
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                            .monospacedDigit()
                    }
                    .padding(.top, 4)

                    sourcesListCard(proposal.sources)
                }
            }
        }
    }

    private func isTextCovered(_ candidate: String, by reference: String) -> Bool {
        let trimmedCandidate = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCandidate.isEmpty else { return true }
        let trimmedReference = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedReference.isEmpty else { return false }

        let normCandidate = normalizeForComparison(trimmedCandidate)
        let normReference = normalizeForComparison(trimmedReference)
        if normReference.contains(normCandidate) {
            return true
        }

        let candidateTokens = Set(normCandidate.split(separator: " ").filter { $0.count >= 4 })
        guard !candidateTokens.isEmpty else { return false }
        let referenceTokens = Set(normReference.split(separator: " ").filter { $0.count >= 4 })
        let overlap = candidateTokens.intersection(referenceTokens).count
        return Double(overlap) / Double(candidateTokens.count) >= 0.55
    }

    private func normalizeForComparison(_ text: String) -> String {
        let folded = text
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
        let cleaned = folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(cleaned)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    private func academicBlockCard(
        title: String,
        icon: String,
        accentColor: Color,
        text: String
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(accentColor)
                .frame(width: 3)
                .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 7) {
                    Image(systemName: icon)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(accentColor)
                        .frame(width: 22, height: 22)
                        .background(accentColor.opacity(0.11))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

                    Text(title)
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

    private func normativeVerdictPill(_ verdict: String) -> some View {
        let color = verdictAccentColor(for: verdict)
        return HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 6.5, height: 6.5)

            Text(verdict)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(color.opacity(0.10))
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(color.opacity(0.28), lineWidth: 0.6)
        )
    }

    private func verdictAccentColor(for verdict: String) -> Color {
        let normalized = verdict
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if normalized.contains("favorable") {
            return Color(red: 0.24, green: 0.52, blue: 0.38)
        }
        if normalized.contains("nuance") {
            return Color(red: 0.76, green: 0.53, blue: 0.18)
        }
        if normalized.contains("critique") || normalized.contains("defavorable") {
            return EditorialTheme.biasRight
        }
        return EditorialTheme.secondaryInk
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
                    activeSheet = .safari(url)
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
