import Foundation

enum PoliticsTheme: String, Codable, CaseIterable, Identifiable, Hashable {
    case all
    case economie
    case energie
    case social
    case securite
    case europe
    case sante

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all: return "Tous"
        case .economie: return "Économie"
        case .energie: return "Énergie & Climat"
        case .social: return "Social & Retraites"
        case .securite: return "Sécurité & Immigration"
        case .europe: return "Europe & International"
        case .sante: return "Éducation & Santé"
        }
    }

    var systemImage: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .economie: return "chart.line.uptrend.xyaxis"
        case .energie: return "leaf"
        case .social: return "person.2"
        case .securite: return "shield"
        case .europe: return "globe.europe.africa"
        case .sante: return "cross.case"
        }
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
    let officialProgramUrl: String
    let proposals: [PolicyProposal]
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

    var politicsTheme: PoliticsTheme? {
        PoliticsTheme(rawValue: theme.lowercased())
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
