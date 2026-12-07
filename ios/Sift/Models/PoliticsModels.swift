import Foundation

enum PoliticsTheme: String, Codable, CaseIterable, Identifiable, Hashable {
    case all
    case economie
    case institutions
    case ecologie
    case europe
    case santeSocial
    case education
    case securite
    case immigration

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all: return "Tous"
        case .economie: return "Économie"
        case .institutions: return "Institutions & société"
        case .ecologie: return "Écologie"
        case .europe: return "Europe"
        case .santeSocial: return "Santé & social"
        case .education: return "Éducation"
        case .securite: return "Sécurité"
        case .immigration: return "Immigration"
        }
    }

    var systemImage: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .economie: return "chart.line.uptrend.xyaxis"
        case .institutions: return "building.columns"
        case .ecologie: return "leaf"
        case .europe: return "globe.europe.africa"
        case .santeSocial: return "cross.case"
        case .education: return "graduationcap"
        case .securite: return "shield"
        case .immigration: return "person.2"
        }
    }

    static func resolve(_ raw: String) -> PoliticsTheme? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let direct = PoliticsTheme(rawValue: trimmed) {
            return direct
        }
        let normalized = trimmed
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)

        for theme in PoliticsTheme.allCases where theme != .all {
            let normalizedRaw = theme.rawValue
                .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            let normalizedDisplay = theme.displayName
                .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            if normalized == normalizedRaw || normalized == normalizedDisplay {
                return theme
            }
        }

        if normalized == "all" || normalized == "tous" { return .all }
        if normalized.contains("econom") || normalized.contains("fisc") || normalized.contains("pouvoir d'achat") || normalized.contains("emploi") || normalized.contains("retrait") { return .economie }
        if normalized.contains("institut") || normalized.contains("societ") || normalized.contains("democrat") || normalized.contains("justice") { return .institutions }
        if normalized.contains("ecolog") || normalized.contains("climat") || normalized.contains("energ") || normalized.contains("environ") { return .ecologie }
        if normalized.contains("europ") || normalized.contains("internation") { return .europe }
        if normalized.contains("sant") || normalized.contains("social") || normalized.contains("solidar") || normalized.contains("logement") { return .santeSocial }
        if normalized.contains("educat") || normalized.contains("ecole") || normalized.contains("universit") || normalized.contains("jeun") { return .education }
        if normalized.contains("securit") || normalized.contains("police") || normalized.contains("defense") { return .securite }
        if normalized.contains("immigr") || normalized.contains("frontiere") || normalized.contains("asile") { return .immigration }
        return nil
    }
}

struct PoliticsDataset: Codable, Hashable {
    let generatedAt: String
    let country: String
    let parties: [PoliticalParty]
    let thinkers: [ThinkerProfile]?
}

struct ThinkerVideoSummary: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let channel: String
    let url: String
    let timestampLabel: String
    let summary: String
    let keyTakeaways: [String]
}

struct ThinkerProfile: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let role: String
    let focusLabel: String
    let bio: String
    let coreIdeas: [PolicyProposal]
    let videos: [ThinkerVideoSummary]
    let academicDebates: String
    let studies: [PolicySource]
}

struct PoliticalParty: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let shortName: String
    let leader: String
    let spectrumLabel: String
    let leaning: Double?
    let officialProgramUrl: String
    let proposals: [PolicyProposal]

    var resolvedLeaning: Double {
        if let leaning { return leaning }
        switch id {
        case "arthaud": return -95
        case "melenchon": return -85
        case "roussel": return -70
        case "tondelier": return -55
        case "glucksmann": return -35
        case "cazeneuve": return -30
        case "villepin": return 10
        case "attal": return 15
        case "philippe": return 25
        case "bertrand": return 45
        case "retailleau": return 55
        case "lisnard": return 64
        case "dupont-aignan": return 72
        case "le-pen": return 85
        case "zemmour": return 90
        default: return 0
        }
    }
}

struct AcademicAnalysis: Codable, Hashable {
    let authorsAndThinkers: String
    let empiricalStudies: String
    let normativeAssessment: String
    let normativeVerdict: String
}

struct PolicyProposal: Codable, Identifiable, Hashable {
    let id: String
    let theme: String
    let title: String
    let summary: String
    let searchQuery: String
    let officialSourceUrl: String
    let feasibility: PolicyFeasibility
    let evidenceSummary: String
    let supportingEvidence: String?
    let contradictingEvidence: String?
    let sources: [PolicySource]
    let academicAnalysis: AcademicAnalysis?

    var politicsTheme: PoliticsTheme? {
        PoliticsTheme.resolve(theme)
    }
}

struct PolicyFeasibility: Codable, Hashable {
    let budget: String
    let legalAndEU: String
    let timeline: String
    let concreteReality: String
}

struct PolicySource: Codable, Identifiable, Hashable {
    let title: String
    let publisherOrJournal: String
    let year: Int?
    let url: String
    let kind: String // "official" | "study" | "institution"

    var id: String {
        "\(kind)|\(url)|\(title)"
    }

    enum CodingKeys: String, CodingKey {
        case title
        case publisherOrJournal
        case year
        case url
        case kind
    }
}
