import Foundation

#if canImport(FoundationModels)
import FoundationModels

@available(iOS 26.0, *)
@Generable
private struct GeneratedResearchPlan {
    @Guide(description: "Concise 3-7 word label naming the real underlying economic, political, legal, social, or scientific phenomenon behind this news story.")
    var subjectLabel: String

    @Guide(description: "One sharp 1-sentence analytical question raised by this story that academic research can test.")
    var coreQuestion: String

    @Guide(description: "2-4 word English academic search phrase targeting peer-reviewed studies and meta-analyses on this phenomenon (no journalist jargon or dates).")
    var primaryQuery: String

    @Guide(description: "Alternative 2-4 word English scholarly search phrase covering the broader policy, legal, or economic mechanism.")
    var secondaryQuery: String

    @Guide(description: "2-4 word English query for classic scholarly books by economists, sociologists, political scientists, or scientists on this subject.")
    var bookQuery: String
}

@available(iOS 26.0, *)
@Generable
private struct GeneratedConfrontation {
    @Guide(description: "Exactly one of: supported, nuanced, contested, overstated — evaluating how the news media coverage holds up against the retrieved academic studies and books.")
    var verdict: String

    @Guide(description: "2 crisp sentences explaining how the news outlets frame this event, what causal claim or assumption is implied, and how perspectives diverge—do NOT just repeat the headline.")
    var mediaStanceSummary: String

    @Guide(description: "2-3 concrete sentences synthesizing what the retrieved empirical studies, meta-analyses, and books actually conclude, citing (Author, Year).")
    var researchConsensusSummary: String

    @Guide(description: "First concrete confrontation nuance contrasting headline certainty with empirical mechanisms, evidence, or time horizons.")
    var nuance1: String

    @Guide(description: "Second concrete nuance or boundary condition drawn directly from one of the cited studies or books.")
    var nuance2: String

    @Guide(description: "Third insight covering trade-offs, institutional context, or what daily news reporting leaves out.")
    var nuance3: String
}
#endif

enum ResearchConfrontationError: LocalizedError {
    case emptyQuery
    case noLiteratureFound

    var errorDescription: String? {
        switch self {
        case .emptyQuery:
            return "Enter a topic or policy concept to query academic literature."
        case .noLiteratureFound:
            return "No matching studies or books found. Try refining the query into broader economic, social, or scientific terms."
        }
    }
}

private struct PhenomenonProfile {
    let mustAny: [String]
    let contextAny: [String]
    let subjectEN: String
    let subjectFR: String
    let questionEN: String
    let questionFR: String
    let oaQuery1: String
    let oaQuery2: String
    let bookQuery: String
    let domainInsightEN: String
    let domainInsightFR: String
    let isHealthOrHardScience: Bool
}

private struct ResearchPlan {
    let subjectLabel: String
    let coreQuestion: String
    let primaryQuery: String
    let secondaryQuery: String
    let bookQuery: String
    let domainInsight: String?
    let allowHardScienceFields: Bool
}

actor AcademicConfrontationService {
    static let shared = AcademicConfrontationService()

    private var memoryCache: [String: ResearchConfrontationReport] = [:]
    private var hasLoadedDiskCache = false

    private static let queryStopWords: Set<String> = [
        "that", "this", "with", "from", "have", "will", "what", "when", "where", "which",
        "about", "after", "amid", "into", "over", "says", "said", "warn", "warns", "slams",
        "slam", "more", "than", "their", "there", "they", "were", "been", "being", "also",
        "could", "would", "should", "live", "updates", "breaking", "latest", "report", "reports",
        "reportedly", "according", "news", "today", "year", "years", "month", "months", "week",
        "weeks", "day", "days", "first", "second", "third", "losing", "faces", "face", "taking",
        "makes", "make", "shows", "show", "leaving", "leaves", "almost", "nothing", "everything",
        "ships", "shipped", "found", "inflict", "greatest", "century", "nearly", "across", "among",
        "billion", "million", "percent", "back", "backed", "dans", "pour", "avec", "plus", "vous",
        "nous", "elles", "sont", "cette", "apres", "avant", "contre", "fait", "face", "comme",
        "entre", "sous", "tout", "tous", "tres", "selon", "annonce", "accuse", "etat", "cinq",
        "deux", "trois", "quatre", "appel", "direct", "sait", "discrete", "etendue", "connait",
        "decede", "proximite", "prend", "dessus", "tout", "change", "devient", "pourrait", "avait",
        "frere", "ex", "ancien", "ancienne", "nouveau", "nouvelle", "vers", "chez", "peut", "etre"
    ]

    private static let blockedHardScienceFields: Set<String> = [
        "Dentistry", "Veterinary", "Nursing", "Pharmacology, Toxicology and Pharmaceutics",
        "Materials Science", "Chemical Engineering", "Chemistry", "Immunology and Microbiology",
        "Physics and Astronomy", "Earth and Planetary Sciences", "Agricultural and Biological Sciences"
    ]

    private static let phenomena: [PhenomenonProfile] = [
        PhenomenonProfile(
            mustAny: ["nvidia", "semiconductor", "semiconductors", "chip ", "chips", "gpu", "gpus", "huawei", "asml", "puces"],
            contextAny: ["export", "china", "chine", "malaysia", "singapore", "smuggl", "sanction", "ban", "server", "taiwan"],
            subjectEN: "Semiconductor Export Controls & Technology Diversion",
            subjectFR: "Contrôles aux exportations de puces & contournement technologique",
            questionEN: "How effective are unilateral semiconductor export controls when intermediaries can reroute hardware across third-country supply chains?",
            questionFR: "Quelle est l’efficacité réelle des contrôles d’exportation de semi-conducteurs face au réacheminement par des pays tiers ?",
            oaQuery1: "export controls semiconductor China",
            oaQuery2: "technology sanctions evasion supply chain trade",
            bookQuery: "semiconductor geopolitics export controls",
            domainInsightEN: "Trade economists show that unilateral export bans frequently trigger transshipment through neutral hubs (like Malaysia or Singapore) unless enforcement tracks end-users rather than borders.",
            domainInsightFR: "Les économistes du commerce montrent que les embargos unilatéraux génèrent souvent des contournements logistiques via des pays tiers lorsque le contrôle s’arrête aux douanes.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["financement", "campagne", "campaign finance", "corruption", "malfaiteurs", "bribery", "embezzlement", "détournement", "libyen"],
            contextAny: ["sarkozy", "président", "president", "condamné", "procès", "appel", "cassation", "election", "prison", "judicial", "court"],
            subjectEN: "Illicit Campaign Finance & Judicial Accountability of Leaders",
            subjectFR: "Financement illicite des campagnes & responsabilité pénale des dirigeants",
            questionEN: "How do campaign finance enforcement and criminal trials of former heads of state affect institutional trust and political deterrence?",
            questionFR: "Comment la répression du financement occulte des campagnes et les procès d’ex-dirigeants affectent-ils la confiance démocratique et la dissuasion ?",
            oaQuery1: "campaign finance corruption political accountability",
            oaQuery2: "prosecution heads of state judicial independence democracy",
            bookQuery: "political corruption campaign finance democracy",
            domainInsightEN: "Political science literature distinguishes legal deterrence (penalizing covert money) from public-opinion backlash, which often splits along partisan lines regardless of verdicts.",
            domainInsightFR: "La science politique distingue la dissuasion juridique des financements occultes de l’effet partisan sur l’opinion, souvent polarisé autour de la légitimité des juges.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["kim jong", "corée du nord", "north korea", "pyongyang"],
            contextAny: ["xi jinping", "chine", "china", "beijing", "pékin", "visite", "summit", "nuclear", "sanction", "russia"],
            subjectEN: "China–North Korea Diplomacy & Sanctions Enforcement",
            subjectFR: "Relations Chine–Corée du Nord & diplomatie sous sanctions",
            questionEN: "What strategic incentives govern Beijing’s willingness to shield or constrain Pyongyang under international sanctions?",
            questionFR: "Quels intérêts stratégiques dictent le soutien ou les limites de Pékin vis-à-vis de Pyongyang sous régime de sanctions ?",
            oaQuery1: "North Korea China relations sanctions diplomacy",
            oaQuery2: "North Korea nuclear deterrence China strategic stability",
            bookQuery: "China North Korea diplomacy nuclear",
            domainInsightEN: "International relations scholars emphasize Beijing’s dual dilemma: preventing regime collapse on its border while avoiding nuclear escalation that justifies stronger US alliances in East Asia.",
            domainInsightFR: "Les spécialistes des relations internationales soulignent le dilemme chinois : éviter un effondrement nord-coréen à sa frontière sans déclencher une escalade nucléaire régionale.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["cyberattaque", "cyberattack", "ransomware", "rançongiciel", "pirates", "hackers", "data breach", "exfiltrées"],
            contextAny: ["chu", "hôpital", "hospital", "santé", "healthcare", "patient", "medical", "clinique"],
            subjectEN: "Hospital Cyberattacks, Ransomware & Patient Safety",
            subjectFR: "Cyberattaques hospitalières, rançongiciels & sécurité des soins",
            questionEN: "What are the clinical mortality, operational disruption, and privacy consequences of ransomware attacks on public hospitals?",
            questionFR: "Quels impacts concrets ont les rançongiciels hospitaliers sur la mortalité clinique, les soins et la fuite des données de santé ?",
            oaQuery1: "hospital cyberattack ransomware healthcare",
            oaQuery2: "healthcare data breach patient safety mortality",
            bookQuery: "healthcare cybersecurity ransomware",
            domainInsightEN: "Medical informatics studies link hospital ransomware incidents not just to data theft, but to measurable emergency-diversion delays and elevated mortality during downtime.",
            domainInsightFR: "Les études en santé publique montrent que les cyberattaques hospitalières entraînent des retards d’urgence et une hausse mesurable des complications cliniques au-delà du vol de données.",
            isHealthOrHardScience: true
        ),
        PhenomenonProfile(
            mustAny: ["crypto", "bitcoin", "defi", "token", "stablecoin", "blockchain", "ethereum", "wlfi", "usd1"],
            contextAny: ["pool", "lenders", "withdraw", "crash", "tumbled", "liquidity", "collapse", "investor", "loss", "bailout"],
            subjectEN: "DeFi Liquidity Runs, Stablecoin Fragility & Investor Risk",
            subjectFR: "Crises de liquidité DeFi, fragilité des jetons crypto & pertes",
            questionEN: "Why do decentralized liquidity pools and lightly regulated crypto lending protocols suffer sudden bank-style runs?",
            questionFR: "Pourquoi les protocoles de finance décentralisée et les jetons adossés subissent-ils des retraits massifs comparables aux paniques bancaires ?",
            oaQuery1: "decentralized finance liquidity run risk",
            oaQuery2: "cryptocurrency crash stablecoin contagion retail investors",
            bookQuery: "cryptocurrency decentralized finance financial stability",
            domainInsightEN: "Financial economists compare DeFi liquidity drains to classic Diamond–Dybvig bank runs without deposit insurance, where governance token volatility amplifies collateral wipeouts.",
            domainInsightFR: "Les économistes financiers rapprochent les crises de liquidité DeFi des paniques bancaires classiques sans assurance des dépôts, aggravées par l’effet de levier des jetons.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["wall st", "nasdaq", "s&p", "stock", "stocks", "bourse", "cac 40", "equities"],
            contextAny: ["a.i.", " ai ", "artificial intelligence", "losing", "rally", "unravel", "bubble", "valuation", "tech"],
            subjectEN: "AI Equity Valuations, Tech Volatility & Market Bubbles",
            subjectFR: "Valorisation boursière de l’IA, volatilité technologique & bulles",
            questionEN: "Do sharp equity pullbacks in AI stocks reflect classic technological over-investment bubbles or rational repricing of capital intensity?",
            questionFR: "Les corrections boursières sur les valeurs d’IA relèvent-elles d’une bulle d’investissement historique ou d’une réévaluation rationnelle de la rentabilité ?",
            oaQuery1: "artificial intelligence stock market valuation volatility",
            oaQuery2: "technology asset bubble equity returns capital investment",
            bookQuery: "financial bubbles technology stock market",
            domainInsightEN: "Financial history (Perez, Shiller) notes that major general-purpose technologies routinely trigger front-loaded capital booms and multi-month drawdowns before productivity gains materialize.",
            domainInsightFR: "L’histoire financière montre que les grandes vagues d’innovation entraînent presque toujours une phase d’euphorie suivie de fortes corrections avant les gains de productivité réels.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["iran", "tehran", "téhéran", "hormuz", "ormuz"],
            contextAny: ["sanction", "strike", "economic crisis", "retaliation", "oil", "nuclear", "conflict", "family", "military"],
            subjectEN: "Geopolitical Retaliation, Energy Chokepoints & Sanctions Shocks",
            subjectFR: "Représailles géopolitiques, risques énergétiques & chocs de sanctions",
            questionEN: "How severely do Middle East conflict escalation and energy supply threats transmit into global inflation and household purchasing power?",
            questionFR: "Dans quelle mesure les tensions géopolitiques autour de l’Iran et de l’énergie se répercutent-elles sur l’inflation mondiale et les ménages ?",
            oaQuery1: "oil price shock geopolitical risk inflation",
            oaQuery2: "Iran economic sanctions global energy markets",
            bookQuery: "oil shocks geopolitics inflation economy",
            domainInsightEN: "Macroeconomic models find that geopolitical threats cause immediate oil-price volatility spikes, though sustained household inflation requires physical supply disruption rather than rhetoric alone.",
            domainInsightFR: "Les modèles macroéconomiques indiquent que la rhétorique militaire provoque une prime de risque immédiate sur le pétrole, mais qu’une inflation durable exige une rupture physique d’approvisionnement.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["coalition", "gouvernement d'union", "motion de censure", "dissolution", "unity government"],
            contextAny: ["israël", "israel", "assemblée", "parliament", "knesset", "parti", "elections", "prime minister"],
            subjectEN: "Coalition Bargaining, Minority Cabinets & Political Stability",
            subjectFR: "Négociations de coalition, gouvernements d’union & stabilité parlementaire",
            questionEN: "Under fragmented parliamentary systems, when do broad unity coalitions stabilize governance versus paralyze policy decision-making?",
            questionFR: "Dans les systèmes parlementaires fragmentés, quand les gouvernements d’union stabilisent-ils l’exécutif et quand paralysent-ils l’action publique ?",
            oaQuery1: "coalition formation parliamentary democracy stability",
            oaQuery2: "Israel coalition politics proportional representation governance",
            bookQuery: "coalition government parliamentary democracy politics",
            domainInsightEN: "Comparative politics shows oversized or crisis unity coalitions extend cabinet survival in the short run but sharpen veto-player gridlock on fiscal and security choices.",
            domainInsightFR: "La science politique comparée montre que les coalitions d’union réduisent le risque de chute immédiate mais accroissent les blocages entre partenaires aux agendas divergents.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["présidentielle", "sondage", "primaires", "candidature unique"],
            contextAny: ["droite", "gauche", "centre", "élysée", "second tour", "poll", "lisnard", "philippe", "attal"],
            subjectEN: "Candidate Selection, Polling Dynamics & Strategic Voting",
            subjectFR: "Sélection des candidats, dynamique des sondages & vote stratégique",
            questionEN: "How reliably do early primary polls and multi-candidate coordination predict general election viability in two-round systems?",
            questionFR: "Dans quelle mesure les sondages précoces et les primaires prédisent-ils la victoire dans un scrutin majoritaire à deux tours ?",
            oaQuery1: "two round election primary polling strategic voting",
            oaQuery2: "electoral coordination political parties polls voter behavior",
            bookQuery: "electoral systems voting behavior polling",
            domainInsightEN: "Electoral studies demonstrate that polls taken 12–18 months out measure name recognition far more than coalition-building capacity or second-round voter transfers.",
            domainInsightFR: "La sociologie électorale montre que les sondages à plus d’un an mesurent surtout la notoriété et prédisent mal les reports de voix d’un scrutin à deux tours.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["tariff", "tariffs", "droits de douane", "tarifs douaniers", "trade war", "guerre commerciale"],
            contextAny: ["import", "trade", "inflation", "prices", "china", "mexico", "canada", "eu", "ue", "export", "customs"],
            subjectEN: "Import Tariffs, Trade Wars & Consumer Price Pass-Through",
            subjectFR: "Droits de douane, guerres commerciales & inflation des prix",
            questionEN: "Who actually bears the cost of import tariffs—foreign exporters or domestic consumers and firms?",
            questionFR: "Qui supporte réellement le coût des droits de douane : les exportateurs étrangers ou les consommateurs et entreprises domestiques ?",
            oaQuery1: "tariffs pass-through consumer prices welfare",
            oaQuery2: "trade war import tariffs employment manufacturing",
            bookQuery: "international trade tariffs protectionism economics",
            domainInsightEN: "Recent empirical studies (Amiti, Redding & Weinstein; Fajgelbaum et al.) find near-complete pass-through of US tariffs onto domestic import prices, raising consumer and input costs.",
            domainInsightFR: "Les études empiriques récentes montrent une répercussion quasi totale des hausses tarifaires sur les prix payés par les importateurs et consommateurs domestiques.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["mercosur"],
            contextAny: ["agricult", "farmer", "éleveur", "viande", "beef", "bovine", "trade", "accord", "deal", "ue", "eu", "macron", "bresil", "brazil"],
            subjectEN: "EU–Mercosur Trade Agreement & Agricultural Impacts",
            subjectFR: "Accord UE–Mercosur, agriculture & normes environnementales",
            questionEN: "What do economic and environmental models estimate for EU–Mercosur trade gains, farm income, and deforestation risk?",
            questionFR: "Qu’estiment les modèles économiques et environnementaux sur l’accord UE–Mercosur pour les agriculteurs européens et la déforestation ?",
            oaQuery1: "Mercosur European Union trade agriculture deforestation",
            oaQuery2: "regional trade agreements agricultural standards environment",
            bookQuery: "international trade agriculture globalization environment",
            domainInsightEN: "CGE trade models generally project modest aggregate GDP gains alongside concentrated income pressure on European beef/poultry producers and heightened Amazon deforestation risk without mirror clauses.",
            domainInsightFR: "Les modèles d’équilibre général prévoient des gains macroéconomiques limités mais une pression ciblée sur certaines filières d’élevage et un risque accru de déforestation sans clauses miroirs.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["smic", "salaire minimum", "minimum wage", "pouvoir d'achat", "prime de noël"],
            contextAny: ["inflation", "gaz", "prix", "emploi", "employment", "ménages", "décembre", "revalorisation"],
            subjectEN: "Minimum Wage Policy, Household Purchasing Power & Employment",
            subjectFR: "Salaire minimum (SMIC), pouvoir d’achat & dynamique de l’emploi",
            questionEN: "Do minimum wage adjustments and targeted household transfers protect low-income purchasing power without hurting employment?",
            questionFR: "Comment les revalorisations du salaire minimum et les aides ciblées affectent-elles le pouvoir d’achat et l’emploi ?",
            oaQuery1: "minimum wage employment meta-analysis",
            oaQuery2: "minimum wage inflation purchasing power low-wage workers France",
            bookQuery: "minimum wage labor economics inequality",
            domainInsightEN: "Modern labor meta-analyses (Dube; Neumark & Shirley) debate employment elasticities around low margins, while highlighting strong wage-compression benefits for the bottom decile.",
            domainInsightFR: "Les méta-analyses récentes en économie du travail confirment une réduction des inégalités salariales dans le bas de l’échelle, avec des effets sur l’emploi très sensibles au niveau relatif du salaire médian.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["retraite", "retraites", "pension", "pensions", "13e mois"],
            contextAny: ["cotisation", "âge", "déficit", "réforme", "retirement", "coûterait", "financement", "senior"],
            subjectEN: "Pension Reform, Retirement Spending & Fiscal Sustainability",
            subjectFR: "Systèmes de retraite, soutenabilité financière & niveau de vie des seniors",
            questionEN: "How do pension benefit expansions versus retirement-age reforms alter fiscal deficits, inequality among retirees, and labor supply?",
            questionFR: "Quels effets ont les hausses de pensions ou les réformes de l’âge de départ sur le déficit public, les inégalités et l’emploi ?",
            oaQuery1: "pension reform fiscal sustainability labor supply",
            oaQuery2: "public pension inequality elderly poverty redistribution",
            bookQuery: "economics pensions aging population social security",
            domainInsightEN: "Public economics research shows demographic aging creates structural pay-as-you-go pressure, where flat pension increases raise fiscal outlays regressive or progressive depending on indexation rules.",
            domainInsightFR: "L’économie publique souligne le dilemme entre adéquation des petites pensions et soutenabilité par répartition face au vieillissement démographique et aux taux d’emploi des seniors.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["dette publique", "déficit public", "sovereign debt", "austérité", "budget ", "loi de finances"],
            contextAny: ["pib", "gdp", "spending", "bond", "emprunt", "tax", "impôt", "cour des comptes", "fmi", "imf"],
            subjectEN: "Public Debt, Fiscal Consolidation & Economic Growth",
            subjectFR: "Dette publique, consolidation budgétaire & multiplicateurs économiques",
            questionEN: "When does deficit reduction stabilize borrowing costs versus trigger recessionary fiscal multipliers?",
            questionFR: "Dans quelles conditions la réduction des déficits publics stabilise-t-elle la dette plutôt que de freiner la croissance ?",
            oaQuery1: "fiscal consolidation debt GDP multiplier empirical",
            oaQuery2: "sovereign debt interest rates austerity economic growth",
            bookQuery: "public debt austerity fiscal policy economics",
            domainInsightEN: "Post-2010 empirical research (Blanchard & Leigh; Auerbach & Gorodnichenko) found fiscal multipliers exceed 1.0 during weak demand, making front-loaded cuts counterproductive.",
            domainInsightFR: "Les travaux empiriques post-2010 montrent que les multiplicateurs budgétaires sont plus élevés en phase de ralentissement, pouvant alourdir le ratio dette/PIB à court terme.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["impôt", "wealth tax", "isf", "ultra-riches", "billionaire", "taxe zucman", "taxation", "évasion fiscale"],
            contextAny: ["inégalités", "inequality", "redistribution", "fiscal", "fortune", "rich", "patrimoine", "budget"],
            subjectEN: "Wealth Taxation, Top-Income Redistribution & Capital Mobility",
            subjectFR: "Fiscalité du patrimoine, inégalités & mobilité du capital",
            questionEN: "What does empirical evidence show about revenue yield, tax avoidance, and inequality reduction from taxing top wealth?",
            questionFR: "Que mesurent les études économiques sur le rendement fiscal, l’exil fiscal et la réduction des inégalités par l’imposition des hauts patrimoines ?",
            oaQuery1: "wealth tax capital mobility inequality empirical",
            oaQuery2: "progressive taxation tax evasion top wealth inequality",
            bookQuery: "capital inequality wealth taxation economics Piketty",
            domainInsightEN: "Economists (Saez & Zucman; Jakobsen et al.) find measurable behavioral asset shifting under porous wealth taxes, while highlighting sharp drops in effective tax rates at the top 0.1% without minimum wealth floors.",
            domainInsightFR: "Les économistes (Saez, Zucman, Bach) observent un taux effectif d’imposition souvent dégressif tout en haut de l’échelle, tout en mesurant l’élasticité d’évitement fiscal.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["bce", "ecb", "federal reserve", "fomc", "taux d'intérêt", "interest rate", "banque centrale", "central bank"],
            contextAny: ["inflation", "monetary", "rate cut", "powell", "lagarde", "credit", "growth"],
            subjectEN: "Central Bank Monetary Policy, Rates & Inflation Transmission",
            subjectFR: "Politique monétaire, taux directeurs & transmission à l’inflation",
            questionEN: "With what lags and distributional trade-offs do central bank rate changes curb inflation versus slow employment?",
            questionFR: "Avec quels délais et coûts sur l’activité et les ménages les variations de taux directeurs agissent-elles sur l’inflation ?",
            oaQuery1: "monetary policy interest rates inflation transmission mechanism",
            oaQuery2: "central bank rate cuts employment inequality households",
            bookQuery: "monetary policy central banking inflation economics",
            domainInsightEN: "Monetary research places peak policy transmission at 12–18 months, with rate hikes curbing demand unevenly across mortgage-indebted households and interest-sensitive sectors.",
            domainInsightFR: "La recherche monétaire situe le plein effet des taux entre 12 et 18 mois, avec des impacts asymétriques sur l’investissement et les ménages emprunteurs.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["immigration", "migrants", "asile", "asylum", "oqtf", "expulsion", "deportation", "sans-papiers"],
            contextAny: ["frontière", "border", "emploi", "labor", "visa", "intégration", "budget", "crime", "refugees"],
            subjectEN: "Immigration Policy, Labor Markets & Fiscal Impact",
            subjectFR: "Politiques migratoires, marché du travail & impact budgétaire",
            questionEN: "What do meta-analyses and longitudinal datasets show regarding immigration’s net fiscal impact, wages, and native employment?",
            questionFR: "Que montrent les méta-analyses économiques sur l’effet réel de l’immigration sur les salaires, l’emploi et les finances publiques ?",
            oaQuery1: "immigration labor market wages native employment meta-analysis",
            oaQuery2: "fiscal impact immigration OECD assimilation",
            bookQuery: "economics of immigration migration labor markets",
            domainInsightEN: "Empirical syntheses across OECD economies consistently find minimal average wage depression for native workers and near-zero net fiscal impacts, varying mainly with immigrant employment rates.",
            domainInsightFR: "Les méta-analyses dans les pays de l’OCDE concluent généralement à un effet très faible sur le salaire moyen des natifs et à un impact budgétaire dépendant surtout du taux d’emploi.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["prison", "incarcération", "récidive", "narcotrafic", "délinquance", "criminalité"],
            contextAny: ["justice", "peine", "condamné", "deterrence", "police", "sentencing", "surpopulation"],
            subjectEN: "Criminal Sentencing, Deterrence & Recidivism Outcomes",
            subjectFR: "Politiques pénales, détention, dissuasion & récidive",
            questionEN: "Do longer custodial sentences deter crime and reduce recidivism compared to swift certainty of punishment and rehabilitation?",
            questionFR: "L’allongement des peines de prison réduit-il la délinquance et la récidive comparé à la certitude de la sanction et aux alternatives ?",
            oaQuery1: "incarceration recidivism deterrence meta-analysis criminology",
            oaQuery2: "prison sentencing alternatives crime rates empirical",
            bookQuery: "criminology incarceration deterrence crime policy",
            domainInsightEN: "Criminological meta-analyses (Nagin; Loeffler) find certainty of apprehension deters far more effectively than sentence severity, while prison crowding often increases post-release reoffending.",
            domainInsightFR: "Les méta-analyses en criminologie montrent que la certitude d’être sanctionné dissuade davantage que la durée de peine, l’incarcération pouvant même accroître la récidive.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["logement", "loyer", "loyers", "immobilier", "rent control", "housing crisis", "crise du logement"],
            contextAny: ["prix", "construction", "mortgage", "hlm", "affordability", "supply", "tenant", "locataire"],
            subjectEN: "Housing Supply Constraints, Rent Regulation & Affordability",
            subjectFR: "Crise du logement, encadrement des loyers & offre immobilière",
            questionEN: "How do rent caps and zoning restrictions compare with supply expansion in addressing urban housing affordability?",
            questionFR: "Quel est l’impact réel de l’encadrement des loyers et des règles d’urbanisme sur l’accessibilité et l’offre de logements ?",
            oaQuery1: "rent control housing supply affordability empirical",
            oaQuery2: "zoning land use regulation housing prices",
            bookQuery: "urban economics housing policy rent affordability",
            domainInsightEN: "Urban economists (Diamond et al.) show strict rent controls shield incumbent tenants in the short run but reduce rental supply over time unless paired with new construction.",
            domainInsightFR: "L’économie urbaine observe que le plafonnement protège les locataires en place à court terme mais tend à contracter l’offre locative s’il n’est pas couplé à la construction.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["climat", "carbone", "émissions", "greenhouse", "climate change", "réchauffement", "cop30", "cop29", "cop31"],
            contextAny: ["transition", "fossil", "taxe", "emissions", "carbon pricing", "energy", "warming"],
            subjectEN: "Climate Policy, Carbon Pricing & Decarbonization Economics",
            subjectFR: "Politiques climatiques, tarification carbone & transition énergétique",
            questionEN: "What combination of carbon pricing, subsidies, and regulation achieves fastest emissions reductions with lowest social backlash?",
            questionFR: "Quelle combinaison entre prix du carbone, subventions et normes réduit le plus efficacement les émissions sans fracture sociale ?",
            oaQuery1: "carbon pricing emissions reduction empirical policy",
            oaQuery2: "climate policy distributional impact green transition",
            bookQuery: "climate economics carbon pricing transition",
            domainInsightEN: "Climate-policy evaluations highlight that carbon pricing cuts emissions effectively but proves politically fragile unless revenues are visibly rebated to lower-income households.",
            domainInsightFR: "Les évaluations montrent l’efficacité environnementale du prix du carbone, mais sa fragilité sociale et politique sans redistribution transparente des recettes aux ménages.",
            isHealthOrHardScience: true
        ),
        PhenomenonProfile(
            mustAny: ["nucléaire", "nuclear", "epr", "reactors", "reactor"],
            contextAny: ["électricité", "edf", "energy", "cost", "grid", "decarbonization", "renewables"],
            subjectEN: "Nuclear Energy Economics, Grid Reliability & Decarbonization",
            subjectFR: "Économie du nucléaire, stabilité du réseau & décarbonation",
            questionEN: "How do levelized and system-integration costs of nuclear power compare against renewables plus storage for low-carbon grids?",
            questionFR: "Comment se comparent les coûts complets du nucléaire et des énergies renouvelables pilotables pour décarboner le système électrique ?",
            oaQuery1: "nuclear power decarbonization grid cost renewables",
            oaQuery2: "nuclear energy construction cost overruns electricity markets",
            bookQuery: "energy transition nuclear power economics",
            domainInsightEN: "Energy-systems modeling contrasts high upfront construction-overrun risks in new reactors against lower marginal balancing and storage costs in deeply decarbonized grids.",
            domainInsightFR: "La modélisation énergétique oppose les risques de dérive de coûts initiaux des réacteurs aux économies de système (réseau et stockage) qu’apporte une base pilotable décarbonée.",
            isHealthOrHardScience: true
        ),
        PhenomenonProfile(
            mustAny: ["intelligence artificielle", "generative ai", "chatgpt", "llm", "artificial intelligence"],
            contextAny: ["emploi", "jobs", "workers", "productivity", "automation", "labor", "wages", "salaries"],
            subjectEN: "AI Automation, Labor Productivity & Workforce Displacement",
            subjectFR: "IA générative, productivité du travail & transformation des emplois",
            questionEN: "Does generative AI primarily augment high-skill productivity or displace routine cognitive employment across firms?",
            questionFR: "L’IA générative augmente-t-elle d’abord la productivité des salariés ou détruit-elle des emplois cognitifs ?",
            oaQuery1: "generative artificial intelligence labor productivity employment",
            oaQuery2: "automation AI inequality wages tasks economics",
            bookQuery: "artificial intelligence work economics automation",
            domainInsightEN: "Early firm-level RCTs (Brynjolfsson et al.; Noy & Zhang) find 14–35% task productivity gains concentrated among less-experienced workers, whereas economy-wide GDP effects lag.",
            domainInsightFR: "Les premières études expérimentales en entreprise montrent de forts gains de productivité sur des tâches ciblées, surtout chez les profils juniors, avant un effet macroéconomique global.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["rumeurs", "désinformation", "cyberharcèlement", "fake news", "transphob", "complot", "conspiracy"],
            contextAny: ["réseaux sociaux", "social media", "viral", "harassment", "platform", "misinformation", "jean-michel", "brigitte"],
            subjectEN: "Online Disinformation, Conspiracy Theories & Viral Harassment",
            subjectFR: "Désinformation en ligne, complotisme & harcèlement viral",
            questionEN: "What psychological and algorithmic dynamics drive political conspiracy rumors to persist despite judicial and factual debunking?",
            questionFR: "Quels mécanismes psychologiques et algorithmiques permettent aux rumeurs complotistes virales de persister malgré les démentis judiciaires ?",
            oaQuery1: "misinformation conspiracy theories social media persistence",
            oaQuery2: "online harassment defamation social networks polarization",
            bookQuery: "misinformation social media conspiracy psychology",
            domainInsightEN: "Communication and psychology research shows conspiracy narratives spread rapidly via identity-protective cognition and algorithmic outrage, making purely factual corrections less effective on committed believers.",
            domainInsightFR: "La psychologie sociale montre que les récits complotistes se diffusent par biais identitaire et amplification algorithmique, limitant l’effet des seuls démentis factuels sur les convaincus.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["grève", "syndicat", "strike", "strikes", "labor union", "trade union"],
            contextAny: ["salaires", "sncf", "fonctionnaires", "wages", "protest", "negotiation", "collective"],
            subjectEN: "Labor Unions, Strike Action & Collective Bargaining",
            subjectFR: "Syndicalisme, grèves & négociations salariales collectives",
            questionEN: "How do union density and industrial action shape real wage growth, inflation dynamics, and workplace inequality?",
            questionFR: "Comment le pouvoir de négociation syndical et les grèves influencent-ils les salaires réels, les inégalités et le dialogue social ?",
            oaQuery1: "labor unions collective bargaining wages inequality",
            oaQuery2: "strikes industrial relations public sector economic impact",
            bookQuery: "labor unions collective bargaining economics",
            domainInsightEN: "Empirical labor research finds collective bargaining significantly compresses wage inequality across firms, though centralized versus sectoral bargaining shapes macro wage-price pass-through.",
            domainInsightFR: "L’économie du travail montre que la négociation collective réduit fortement les écarts salariaux internes, avec des effets variables selon le degré de centralisation.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["antitrust", "monopole", "digital markets act", "dma", "concurrence"],
            contextAny: ["google", "apple", "meta", "amazon", "microsoft", "commission", "doj", "ftc", "platform"],
            subjectEN: "Big Tech Antitrust, Platform Power & Market Competition",
            subjectFR: "Régulation antitrust des géants du numérique & concurrence",
            questionEN: "Does structural antitrust enforcement against digital gatekeepers foster innovation or degrade consumer platform integration?",
            questionFR: "Le démantèlement ou l’encadrement antitrust des plateformes numériques stimule-t-il l’innovation et la concurrence réelle ?",
            oaQuery1: "antitrust digital platforms competition innovation",
            oaQuery2: "big tech regulation Digital Markets Act consumer welfare",
            bookQuery: "antitrust digital platforms monopoly economics",
            domainInsightEN: "Competition economists note that zero-price platform markets break traditional price-based antitrust tests, shifting scrutiny toward killer acquisitions, self-preferencing, and data lock-in.",
            domainInsightFR: "Les économistes de la concurrence soulignent que la gratuité apparente des services impose d’évaluer la captation des données, l’auto-préférence et le rachat de concurrents.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["ukraine", "russie", "russia", "otan", "nato", "poutine", "putin", "zelensky"],
            contextAny: ["front", "armes", "weapons", "aid", "sanctions", "ceasefire", "cease-fire", "war", "guerre", "trêve"],
            subjectEN: "War Attrition, Western Sanctions & Defense Industrial Capacity",
            subjectFR: "Guerre d’attrition, sanctions économiques & économie de défense",
            questionEN: "How do economic sanctions and military-industrial bottlenecks alter conflict duration and bargaining leverage in interstate wars?",
            questionFR: "Comment les sanctions économiques et la capacité industrielle de défense influencent-elles la durée et l’issue des conflits interétatiques ?",
            oaQuery1: "economic sanctions interstate war effectiveness",
            oaQuery2: "Russia Ukraine war sanctions energy trade defense",
            bookQuery: "economic sanctions warfare geopolitics",
            domainInsightEN: "Security studies emphasize that financial and export sanctions rarely compel rapid battlefield capitulation alone, instead eroding long-run fiscal and high-tech industrial capacity.",
            domainInsightFR: "La recherche en stratégie montre que les sanctions économiques imposent rarement une capitulation rapide, mais dégradent dans la durée la base industrielle et technologique.",
            isHealthOrHardScience: false
        ),
        PhenomenonProfile(
            mustAny: ["accident", "crash", "écrasé", "ecrase"],
            contextAny: ["ulm", "avion", "aircraft", "pilote", "aviation", "vol", "hélicoptère", "train", "railway"],
            subjectEN: "General & Light Aviation Safety Factors & Accident Risk",
            subjectFR: "Sécurité aérienne, aviation légère (ULM) & facteurs d’accidents",
            questionEN: "What primary human, mechanical, and weather risk factors drive fatal accidents in ultralight and general aviation?",
            questionFR: "Quels facteurs humains, météorologiques et techniques expliquent la majorité des accidents mortels en aviation légère et ULM ?",
            oaQuery1: "general aviation ultralight aircraft accident risk factors",
            oaQuery2: "aviation safety human factors weather fatal crash",
            bookQuery: "aviation safety human factors",
            domainInsightEN: "Aviation safety studies consistently attribute over 70% of general and ultralight fatalities to loss of control, spatial disorientation, or adverse weather decisions rather than airframe failure.",
            domainInsightFR: "Les études de sécurité aérienne attribuent plus de 70 % des accidents mortels en aviation légère au facteur humain, à la perte de contrôle ou aux conditions météorologiques.",
            isHealthOrHardScience: true
        )
    ]

    nonisolated static func buildAcademicQuery(for story: StoryItem) -> String {
        if let profile = matchPhenomenon(for: story) {
            return profile.oaQuery1
        }
        return extractFallbackKeywords(from: story).prefix(4).joined(separator: " ")
    }

    private nonisolated static func matchPhenomenon(for story: StoryItem) -> PhenomenonProfile? {
        let joinedArticles = story.articles.prefix(6).map(\.title).joined(separator: " ")
        let hay = " \(story.title) \(story.summary) \((story.resume ?? []).joined(separator: " ")) \(joinedArticles) ".lowercased()

        for p in phenomena {
            if p.mustAny.contains(where: { hay.contains($0) }) && p.contextAny.contains(where: { hay.contains($0) }) {
                return p
            }
        }
        return nil
    }

    private nonisolated static func extractFallbackKeywords(from story: StoryItem) -> [String] {
        var normalized = "\(story.title) \(story.summary) \((story.resume ?? []).first ?? "")"
        normalized = normalized.replacingOccurrences(of: #"\bA\.I\.?"#, with: "artificial intelligence", options: [.regularExpression, .caseInsensitive])
        normalized = normalized.replacingOccurrences(of: #"\bU\.S\.?"#, with: "united states", options: [.regularExpression, .caseInsensitive])
        normalized = normalized.replacingOccurrences(of: #"\bE\.U\.?"#, with: "european union", options: [.regularExpression, .caseInsensitive])

        let ascii = normalized
            .folding(options: .diacriticInsensitive, locale: .current)
            .lowercased()

        let rawTokens = ascii.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { w in
                w.count >= 4 && !queryStopWords.contains(w) && Int(w) == nil
            }

        var counts: [String: (firstIdx: Int, count: Int)] = [:]
        for (idx, tok) in rawTokens.enumerated() {
            if var existing = counts[tok] {
                existing.count += 1
                counts[tok] = existing
            } else {
                counts[tok] = (idx, 1)
            }
        }

        // Prioritize words appearing across both title & summary/brief
        let sorted = counts.sorted { a, b in
            if a.value.count != b.value.count { return a.value.count > b.value.count }
            return a.value.firstIdx < b.value.firstIdx
        }
        return Array(sorted.map(\.key).prefix(5))
    }

    func cachedReport(for storyId: String) -> ResearchConfrontationReport? {
        loadDiskCacheIfNeeded()
        if let auto = memoryCache["\(storyId)|auto"] {
            return auto
        }
        return memoryCache.first(where: { $0.key.hasPrefix("\(storyId)|") })?.value
    }

    func confront(story: StoryItem, customQuery: String? = nil) async throws -> ResearchConfrontationReport {
        loadDiskCacheIfNeeded()
        let rawCustom = (customQuery ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let autoDefaultQuery = Self.buildAcademicQuery(for: story)
        let isCustomOverride = !rawCustom.isEmpty && rawCustom.caseInsensitiveCompare(autoDefaultQuery) != .orderedSame

        let cacheKey = "\(story.id)|\(isCustomOverride ? rawCustom.lowercased() : "auto")"
        if let cached = memoryCache[cacheKey] {
            return cached
        }

        let plan = await buildResearchPlan(for: story, customOverride: isCustomOverride ? rawCustom : nil)
        guard plan.primaryQuery.count >= 2 else { throw ResearchConfrontationError.emptyQuery }

        async let primaryWorksTask = fetchOpenAlexWorks(
            query: plan.primaryQuery,
            minCitations: 3,
            perPage: 10,
            forceMetaHint: false
        )
        async let secondaryWorksTask = fetchOpenAlexWorks(
            query: plan.secondaryQuery,
            minCitations: 2,
            perPage: 8,
            forceMetaHint: false
        )
        async let metaWorksTask = fetchOpenAlexWorks(
            query: "\(plan.primaryQuery) meta-analysis systematic review",
            minCitations: 2,
            perPage: 5,
            forceMetaHint: true
        )
        async let crossRefTask = fetchCrossRefWorks(query: plan.primaryQuery, rows: 5)
        async let openLibTask = fetchOpenLibraryBooks(query: plan.bookQuery, limit: 6)

        var candidates = await primaryWorksTask + secondaryWorksTask + metaWorksTask + crossRefTask + openLibTask

        if candidates.count < 4 {
            let broadOA = await fetchOpenAlexWorks(
                query: plan.primaryQuery,
                minCitations: 0,
                perPage: 8,
                forceMetaHint: false
            )
            candidates.append(contentsOf: broadOA)
        }

        let combinedFilterQuery = "\(plan.primaryQuery) \(plan.secondaryQuery)"
        let ranked = rankAndSelectWorks(
            candidates,
            query: combinedFilterQuery,
            allowHardScienceFields: plan.allowHardScienceFields,
            limit: 8
        )
        guard !ranked.isEmpty else {
            throw ResearchConfrontationError.noLiteratureFound
        }

        let report = await buildReport(for: story, plan: plan, works: ranked)
        memoryCache[cacheKey] = report
        if !isCustomOverride {
            memoryCache["\(story.id)|auto"] = report
        }
        saveDiskCache()
        return report
    }

    // MARK: - Plan Builder (Apple Intelligence Pass 1 + Phenomenon + Wikipedia FR->EN)

    private func buildResearchPlan(for story: StoryItem, customOverride: String?) async -> ResearchPlan {
        let isFr = story.region == "fr"
        let matched = Self.matchPhenomenon(for: story)

        if let custom = customOverride {
            let bridged = isFr ? (await bridgeFrenchToEnglishWikipedia(query: custom) ?? custom) : custom
            return ResearchPlan(
                subjectLabel: matched.map { isFr ? $0.subjectFR : $0.subjectEN } ?? custom,
                coreQuestion: matched.map { isFr ? $0.questionFR : $0.questionEN }
                    ?? (isFr ? "Que montrent les travaux académiques empiriques sur « \(custom) » face au traitement médiatique ?"
                             : "What does empirical scholarship show regarding “\(custom)” compared to news framing?"),
                primaryQuery: bridged,
                secondaryQuery: custom,
                bookQuery: bridged,
                domainInsight: matched.map { isFr ? $0.domainInsightFR : $0.domainInsightEN },
                allowHardScienceFields: true
            )
        }

        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability,
               let aiPlan = await extractPlanWithAppleIntelligence(story: story, matched: matched) {
                return aiPlan
            }
        }
        #endif

        if let m = matched {
            return ResearchPlan(
                subjectLabel: isFr ? m.subjectFR : m.subjectEN,
                coreQuestion: isFr ? m.questionFR : m.questionEN,
                primaryQuery: m.oaQuery1,
                secondaryQuery: m.oaQuery2,
                bookQuery: m.bookQuery,
                domainInsight: isFr ? m.domainInsightFR : m.domainInsightEN,
                allowHardScienceFields: m.isHealthOrHardScience
            )
        }

        let fallbackWords = Self.extractFallbackKeywords(from: story)
        let baseQuery = fallbackWords.prefix(4).joined(separator: " ")
        var bridgedQuery = baseQuery
        if isFr && !fallbackWords.isEmpty {
            if let enWiki = await bridgeFrenchToEnglishWikipedia(query: fallbackWords.prefix(4).joined(separator: " ")) {
                bridgedQuery = enWiki
            }
        }

        return ResearchPlan(
            subjectLabel: story.title,
            coreQuestion: isFr
                ? "Quels mécanismes économiques, politiques ou scientifiques identifient les chercheurs derrière ce sujet d’actualité ?"
                : "What underlying economic, political, or scientific findings emerge in scholarly research on this topic?",
            primaryQuery: bridgedQuery,
            secondaryQuery: fallbackWords.prefix(3).joined(separator: " "),
            bookQuery: bridgedQuery,
            domainInsight: nil,
            allowHardScienceFields: story.category.lowercased() == "tech"
        )
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private func extractPlanWithAppleIntelligence(story: StoryItem, matched: PhenomenonProfile?) async -> ResearchPlan? {
        let isFr = story.region == "fr"
        let langHint = isFr ? "Write subjectLabel and coreQuestion in French. Write primaryQuery, secondaryQuery, and bookQuery in concise 2-4 word English."
                            : "Write all fields in English."
        let brief = ([story.summary] + (story.resume ?? []).prefix(2)).joined(separator: " ").prefix(700)

        let session = LanguageModelSession(
            instructions: """
            You are an expert research librarian in economics, sociology, political science, law, and empirical sciences.
            Extract the TRUE underlying structural phenomenon behind a breaking news story and formulate tight, high-precision scholarly search queries (never use breaking-news verbs, dates, or minor local place names). \(langHint)
            """
        )

        let prompt = """
        Headline: \(story.title)
        Brief: \(brief)

        Identify the core academic subject, one sharp analytical question for literature confrontation, and concise 2-4 word search queries for OpenAlex & Open Library.
        """

        do {
            let res = try await session.respond(to: prompt, generating: GeneratedResearchPlan.self)
            let subject = cleanWhitespace(res.content.subjectLabel)
            let question = cleanWhitespace(res.content.coreQuestion)
            let q1 = cleanSearchTerms(res.content.primaryQuery)
            let q2 = cleanSearchTerms(res.content.secondaryQuery)
            let bq = cleanSearchTerms(res.content.bookQuery)
            guard !subject.isEmpty, !question.isEmpty, q1.count >= 4 else { return nil }

            let allowsScience = matched?.isHealthOrHardScience ?? (story.category.lowercased() == "tech" || q1.lowercased().contains("health") || q1.lowercased().contains("climate") || q1.lowercased().contains("energy"))
            return ResearchPlan(
                subjectLabel: subject,
                coreQuestion: question,
                primaryQuery: q1,
                secondaryQuery: q2.isEmpty ? q1 : q2,
                bookQuery: bq.isEmpty ? q1 : bq,
                domainInsight: matched.map { isFr ? $0.domainInsightFR : $0.domainInsightEN },
                allowHardScienceFields: allowsScience
            )
        } catch {
            return nil
        }
    }
    #endif

    private func bridgeFrenchToEnglishWikipedia(query: String) async -> String? {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let searchURL = URL(string: "https://fr.wikipedia.org/w/api.php?action=query&list=search&srsearch=\(encoded)&srlimit=2&format=json&origin=*") else {
            return nil
        }
        var req = URLRequest(url: searchURL, timeoutInterval: 5.0)
        req.setValue("SiftNewsReader/1.0 (https://xeroxprv.github.io/Sift/)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let q = json["query"] as? [String: Any],
                  let hits = q["search"] as? [[String: Any]], !hits.isEmpty else {
                return nil
            }
            let titles = hits.compactMap { $0["title"] as? String }.joined(separator: "|")
            guard let encTitles = titles.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let langURL = URL(string: "https://fr.wikipedia.org/w/api.php?action=query&titles=\(encTitles)&prop=langlinks&lllang=en&format=json&origin=*") else {
                return nil
            }
            var req2 = URLRequest(url: langURL, timeoutInterval: 5.0)
            req2.setValue("SiftNewsReader/1.0 (https://xeroxprv.github.io/Sift/)", forHTTPHeaderField: "User-Agent")
            let (data2, _) = try await URLSession.shared.data(for: req2)
            guard let json2 = try JSONSerialization.jsonObject(with: data2) as? [String: Any],
                  let q2 = json2["query"] as? [String: Any],
                  let pages = q2["pages"] as? [String: [String: Any]] else {
                return nil
            }
            let enTitles = pages.values.flatMap { page -> [String] in
                (page["langlinks"] as? [[String: Any]] ?? []).compactMap { $0["*"] as? String }
            }
            guard let firstEN = enTitles.first else { return nil }
            return cleanSearchTerms(firstEN).components(separatedBy: " ").prefix(4).joined(separator: " ")
        } catch {
            return nil
        }
    }

    // MARK: - OpenAlex (`title_and_abstract.search`)

    private func fetchOpenAlexWorks(query: String, minCitations: Int, perPage: Int, forceMetaHint: Bool) async -> [AcademicWorkItem] {
        let sanitized = cleanSearchTerms(query)
        guard sanitized.count >= 3 else { return [] }

        var filterParts = ["has_abstract:true", "type:article|review|book|report"]
        if minCitations > 0 {
            filterParts.append("cited_by_count:>\(minCitations)")
        }
        filterParts.append("title_and_abstract.search:\(sanitized)")

        var comps = URLComponents(string: "https://api.openalex.org/works")
        comps?.queryItems = [
            URLQueryItem(name: "filter", value: filterParts.joined(separator: ",")),
            URLQueryItem(name: "sort", value: "cited_by_count:desc"),
            URLQueryItem(name: "per-page", value: String(perPage)),
            URLQueryItem(name: "mailto", value: "sift@example.org")
        ]
        guard let url = comps?.url else { return [] }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8.0)
        req.setValue("SiftNewsReader/1.0 (mailto:sift@example.org)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return []
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [[String: Any]] else {
                return []
            }

            return results.compactMap { work -> AcademicWorkItem? in
                guard let rawTitle = work["title"] as? String else { return nil }
                let title = cleanWhitespace(rawTitle)
                guard title.count >= 6 else { return nil }

                let invIdx = work["abstract_inverted_index"] as? [String: [Int]]
                let abstract = reconstructAbstract(from: invIdx)
                let typeStr = (work["type"] as? String ?? "").lowercased()
                let citations = work["cited_by_count"] as? Int ?? 0
                let year = work["publication_year"] as? Int

                let fieldRaw = (((work["primary_topic"] as? [String: Any])?["field"] as? [String: Any])?["display_name"] as? String) ?? ""
                let rawDiscipline = mapDiscipline(field: fieldRaw, title: title, abstract: abstract)

                let authorships = work["authorships"] as? [[String: Any]] ?? []
                let authorNames = authorships.prefix(3).compactMap { ($0["author"] as? [String: Any])?["display_name"] as? String }
                let authors = authorNames.isEmpty ? "Scholarly Author" : authorsString(names: authorNames, totalCount: authorships.count)

                var institution: String?
                if let firstAuth = authorships.first,
                   let insts = firstAuth["institutions"] as? [[String: Any]],
                   let instName = insts.first?["display_name"] as? String {
                    institution = instName
                } else if let sourceVenue = ((work["primary_location"] as? [String: Any])?["source"] as? [String: Any])?["display_name"] as? String {
                    institution = sourceVenue
                }

                let lowerCombined = "\(title) \(abstract)".lowercased()
                let instLower = (institution ?? "").lowercased()
                let tier: AcademicWorkTier
                if forceMetaHint || typeStr == "review" || lowerCombined.contains("meta-analysis") || lowerCombined.contains("systematic review") || lowerCombined.contains("méta-analyse") {
                    tier = .metaAnalysis
                } else if typeStr == "book" || typeStr == "monograph" {
                    tier = .scholarlyBook
                } else if typeStr == "report" || typeStr == "preprint" || instLower.contains("nber") || instLower.contains("national bureau of economic research") || instLower.contains("imf") || instLower.contains("oecd") || instLower.contains("world bank") || instLower.contains("cepr") || instLower.contains("brookings") || instLower.contains("iza") {
                    tier = .policyReport
                } else {
                    tier = .empiricalStudy
                }

                let doi = (work["doi"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let landing = ((work["primary_location"] as? [String: Any])?["landing_page_url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let oaID = (work["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let canonicalURL = [doi, landing, oaID].compactMap { $0 }.first { $0.hasPrefix("https://") } ?? ""
                guard !canonicalURL.isEmpty else { return nil }

                let oaURL = ((work["open_access"] as? [String: Any])?["oa_url"] as? String)
                    ?? ((work["best_oa_location"] as? [String: Any])?["pdf_url"] as? String)
                let validPDF = (oaURL?.hasPrefix("https://") == true && oaURL != canonicalURL) ? oaURL : nil

                let keyFinding = extractKeyFinding(from: abstract, fallbackTitle: title)
                guard !keyFinding.isEmpty else { return nil }

                // Store fieldRaw temporarily check? Notice mapDiscipline preserved unknown fieldRaw if hard science, so rankAndSelectWorks can filter against blockedHardScienceFields
                let disciplineLabel = Self.blockedHardScienceFields.contains(fieldRaw) ? fieldRaw : rawDiscipline

                return AcademicWorkItem(
                    id: "oa|\(canonicalURL)",
                    title: title,
                    authors: authors,
                    institution: institution,
                    year: year,
                    tier: tier,
                    discipline: disciplineLabel,
                    citationCount: citations,
                    keyFinding: keyFinding,
                    url: canonicalURL,
                    pdfURL: validPDF
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - CrossRef

    private func fetchCrossRefWorks(query: String, rows: Int) async -> [AcademicWorkItem] {
        var comps = URLComponents(string: "https://api.crossref.org/works")
        comps?.queryItems = [
            URLQueryItem(name: "query.title", value: cleanSearchTerms(query)),
            URLQueryItem(name: "rows", value: String(rows)),
            URLQueryItem(name: "filter", value: "type:report,type:monograph,type:book,type:journal-article")
        ]
        guard let url = comps?.url else { return [] }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8.0)
        req.setValue("SiftNewsReader/1.0 (mailto:sift@example.org)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return []
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let msg = json["message"] as? [String: Any],
                  let items = msg["items"] as? [[String: Any]] else {
                return []
            }

            return items.compactMap { item -> AcademicWorkItem? in
                guard let titles = item["title"] as? [String], let rawTitle = titles.first else { return nil }
                let title = cleanWhitespace(rawTitle)
                guard title.count >= 6 else { return nil }

                let rawAbs = (item["abstract"] as? String ?? "")
                    .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
                let abstract = cleanWhitespace(rawAbs)
                guard abstract.count >= 45 else { return nil }

                let authorList = item["author"] as? [[String: Any]] ?? []
                let names = authorList.prefix(3).compactMap { a -> String? in
                    let g = a["given"] as? String ?? ""
                    let f = a["family"] as? String ?? ""
                    let full = "\(g) \(f)".trimmingCharacters(in: .whitespaces)
                    return full.isEmpty ? nil : full
                }
                let authors = names.isEmpty ? ((item["publisher"] as? String) ?? "Research Institution") : authorsString(names: names, totalCount: authorList.count)
                let institution = (item["container-title"] as? [String])?.first ?? (item["publisher"] as? String)

                var year: Int?
                if let issued = (item["issued"] as? [String: Any])?["date-parts"] as? [[Int]],
                   let firstYear = issued.first?.first {
                    year = firstYear
                }

                let typeStr = (item["type"] as? String ?? "").lowercased()
                let tier: AcademicWorkTier
                if title.lowercased().contains("meta-analysis") || title.lowercased().contains("systematic review") {
                    tier = .metaAnalysis
                } else if typeStr.contains("book") || typeStr == "monograph" {
                    tier = .scholarlyBook
                } else if typeStr == "report" {
                    tier = .policyReport
                } else {
                    tier = .empiricalStudy
                }

                guard let doi = item["DOI"] as? String, !doi.isEmpty else { return nil }
                let canonicalURL = "https://doi.org/\(doi)"
                let citations = item["is-referenced-by-count"] as? Int ?? 0

                return AcademicWorkItem(
                    id: "cr|\(doi)",
                    title: title,
                    authors: authors,
                    institution: institution,
                    year: year,
                    tier: tier,
                    discipline: mapDiscipline(field: "", title: title, abstract: abstract),
                    citationCount: citations,
                    keyFinding: extractKeyFinding(from: abstract, fallbackTitle: title),
                    url: canonicalURL,
                    pdfURL: nil
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - Open Library Books

    private func fetchOpenLibraryBooks(query: String, limit: Int) async -> [AcademicWorkItem] {
        var comps = URLComponents(string: "https://openlibrary.org/search.json")
        comps?.queryItems = [
            URLQueryItem(name: "q", value: cleanSearchTerms(query)),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "fields", value: "key,title,author_name,first_publish_year,edition_count,subject,publisher")
        ]
        guard let url = comps?.url else { return [] }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8.0)
        req.setValue("SiftNewsReader/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return []
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let docs = json["docs"] as? [[String: Any]] else {
                return []
            }

            return docs.compactMap { doc -> AcademicWorkItem? in
                guard let key = doc["key"] as? String,
                      let rawTitle = doc["title"] as? String,
                      let authorsArr = doc["author_name"] as? [String], !authorsArr.isEmpty else {
                    return nil
                }
                let title = cleanWhitespace(rawTitle)
                let editionCount = doc["edition_count"] as? Int ?? 1
                let year = doc["first_publish_year"] as? Int
                let subjectsArr = doc["subject"] as? [String] ?? []
                let subjectsLower = subjectsArr.joined(separator: " ").lowercased()
                if subjectsLower.contains("juvenile fiction") || subjectsLower.contains("poetry") || subjectsLower.contains("romance") {
                    return nil
                }

                let subjects = subjectsArr.prefix(4).joined(separator: ", ")
                let publisher = (doc["publisher"] as? [String])?.first
                let authors = authorsString(names: Array(authorsArr.prefix(2)), totalCount: authorsArr.count)
                let urlStr = "https://openlibrary.org\(key)"

                let keyFinding = subjects.isEmpty
                    ? "Published monograph (\(editionCount) edition\(editionCount == 1 ? "" : "s")) analyzing \(title)."
                    : "Scholarly book (\(editionCount) edition\(editionCount == 1 ? "" : "s")) examining \(subjects)."

                return AcademicWorkItem(
                    id: "ol|\(key)",
                    title: title,
                    authors: authors,
                    institution: publisher,
                    year: year,
                    tier: .scholarlyBook,
                    discipline: mapDiscipline(field: subjects, title: title, abstract: subjects),
                    citationCount: editionCount * 12,
                    keyFinding: keyFinding,
                    url: urlStr,
                    pdfURL: nil
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - Helpers & Strict Ranking

    private func reconstructAbstract(from inverted: [String: [Int]]?) -> String {
        guard let inverted, !inverted.isEmpty else { return "" }
        var maxIdx = 0
        for positions in inverted.values {
            if let m = positions.max(), m > maxIdx { maxIdx = m }
        }
        let cappedMax = min(maxIdx, 420)
        var words = Array(repeating: "", count: cappedMax + 1)
        for (word, positions) in inverted {
            for pos in positions where pos >= 0 && pos <= cappedMax {
                words[pos] = word
            }
        }
        return cleanWhitespace(words.filter { !$0.isEmpty }.joined(separator: " "))
    }

    private func extractKeyFinding(from abstract: String, fallbackTitle: String) -> String {
        let clean = cleanWhitespace(abstract)
        guard !clean.isEmpty else { return fallbackTitle }
        let sentences = clean.components(separatedBy: ". ")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 35 }
        guard !sentences.isEmpty else { return String(clean.prefix(260)) }

        let skipLeadIns = ["this paper examines", "in this paper we", "in this article", "this study explores", "this chapter discusses", "the purpose of this", "little is known"]
        let findingCues = ["we find", "results show", "results indicate", "evidence shows", "findings suggest", "meta-analysis", "leads to", "reduces", "increases", "significantly", "however", "in contrast", "fail to", "estimate", "conclude", "suggests that"]

        let scored = sentences.enumerated().map { idx, s -> (idx: Int, score: Int, text: String) in
            let low = s.lowercased()
            let skipPenalty = skipLeadIns.contains(where: { low.hasPrefix($0) || low.contains($0) }) ? -4 : 0
            let hits = findingCues.filter { low.contains($0) }.count
            let hasNumber = low.range(of: #"\d"#, options: .regularExpression) != nil ? 2 : 0
            let posScore = idx > 0 ? 1 : 0
            return (idx, hits * 3 + hasNumber + posScore + skipPenalty, s)
        }

        let bestIdxs = Set(scored.sorted { $0.score > $1.score }.prefix(2).map(\.idx))
        let chosen = sentences.enumerated()
            .filter { bestIdxs.contains($0.offset) }
            .map { $0.element.hasSuffix(".") || $0.element.hasSuffix("?") ? $0.element : "\($0.element)." }
            .joined(separator: " ")

        if chosen.count > 290 {
            let cut = String(chosen.prefix(286))
            if let sp = cut.lastIndex(of: " ") {
                return String(cut[..<sp]) + "…"
            }
            return cut + "…"
        }
        return chosen
    }

    private func mapDiscipline(field: String, title: String, abstract: String) -> String {
        let hay = "\(field) \(title) \(abstract)".lowercased()
        if hay.contains("econom") || hay.contains("financ") || hay.contains("tariff") || hay.contains("inflation") || hay.contains("wage") || hay.contains("fiscal") || hay.contains("trade") {
            return "Economics"
        }
        if hay.contains("sociolog") || hay.contains("inequalit") || hay.contains("demograph") || hay.contains("housing") || hay.contains("migration") || hay.contains("misinformation") {
            return "Sociology"
        }
        if hay.contains("medicin") || hay.contains("health") || hay.contains("epidemiolog") || hay.contains("clinical") || hay.contains("hospital") || hay.contains("ransomware") {
            return "Public Health"
        }
        if hay.contains("climate") || hay.contains("environment") || hay.contains("carbon") || hay.contains("energy") || hay.contains("nuclear") {
            return "Climate & Energy"
        }
        if hay.contains("politic") || hay.contains("elect") || hay.contains("parliam") || hay.contains("treaty") || hay.contains("diplom") || hay.contains("coalition") || hay.contains("sanction") {
            return "Political Science"
        }
        if hay.contains("psycholog") || hay.contains("mental") || hay.contains("cognit") || hay.contains("conspirac") {
            return "Psychology"
        }
        if hay.contains("computer") || hay.contains("artificial intelligence") || hay.contains("machine learning") || hay.contains("cyber") {
            return "AI & Computing"
        }
        if hay.contains("law") || hay.contains("legal") || hay.contains("constitut") || hay.contains("court") || hay.contains("campaign finance") || hay.contains("corruption") {
            return "Law & Policy"
        }
        return field.isEmpty ? "Social Science" : field
    }

    private func rankAndSelectWorks(
        _ works: [AcademicWorkItem],
        query: String,
        allowHardScienceFields: Bool,
        limit: Int
    ) -> [AcademicWorkItem] {
        let ignoreInScoring: Set<String> = ["meta", "analysis", "systematic", "review", "empirical", "evidence", "impact", "effects"]
        let qTokens = Set(
            query.lowercased()
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { $0.count >= 4 && !ignoreInScoring.contains($0) }
        )

        var seenTitles = Set<String>()
        var scored: [(score: Double, item: AcademicWorkItem)] = []

        for item in works {
            if !allowHardScienceFields && Self.blockedHardScienceFields.contains(item.discipline) {
                continue
            }

            let normTitle = item.title.lowercased()
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            guard !normTitle.isEmpty, seenTitles.insert(normTitle).inserted else { continue }

            let titleLow = item.title.lowercased()
            let fullHay = "\(titleLow) \(item.keyFinding.lowercased())"

            let stems = qTokens.map { String($0.prefix(min($0.count, 5))) }
            let titleHits = Set(stems.filter { titleLow.contains($0) }).count
            let totalHits = Set(stems.filter { fullHay.contains($0) }).count

            let requiredHits = stems.count >= 2 ? 2 : 1
            if item.tier == .scholarlyBook {
                guard titleHits >= 1 && totalHits >= requiredHits else { continue }
            } else {
                guard totalHits >= requiredHits || titleHits >= 2 else { continue }
            }

            let titleRatio = stems.isEmpty ? 0.5 : Double(titleHits) / Double(stems.count)
            let bodyRatio = stems.isEmpty ? 0.5 : Double(totalHits) / Double(stems.count)
            let tierBonus: Double
            switch item.tier {
            case .metaAnalysis: tierBonus = 2.4
            case .empiricalStudy: tierBonus = 1.9
            case .policyReport: tierBonus = 1.8
            case .scholarlyBook: tierBonus = 1.1
            }
            let citeScore = log10(Double(max(1, item.citationCount + 1)))
            let recencyBonus = (item.year ?? 2000) >= 2018 ? 0.7 : 0.0
            let totalScore = titleRatio * 4.5 + bodyRatio * 2.5 + tierBonus + citeScore * 0.75 + recencyBonus
            scored.append((totalScore, item))
        }

        let sorted = scored.sorted { $0.score > $1.score }.map(\.item)
        var finalList: [AcademicWorkItem] = []
        var bookCount = 0
        for item in sorted {
            if item.tier == .scholarlyBook {
                if bookCount >= 2 { continue }
                bookCount += 1
            }
            finalList.append(item)
            if finalList.count >= limit { break }
        }
        return finalList
    }

    // MARK: - Confrontation Synthesis

    private func buildReport(for story: StoryItem, plan: ResearchPlan, works: [AcademicWorkItem]) async -> ResearchConfrontationReport {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability,
               let aiReport = await synthesizeWithAppleIntelligence(story: story, plan: plan, works: works) {
                return aiReport
            }
        }
        #endif

        return buildDeterministicReport(story: story, plan: plan, works: works)
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private func synthesizeWithAppleIntelligence(story: StoryItem, plan: ResearchPlan, works: [AcademicWorkItem]) async -> ResearchConfrontationReport? {
        let isFrench = story.region == "fr"
        let langHint = isFrench ? "Respond strictly in French." : "Respond strictly in English."
        let mediaText = ([story.title, story.summary] + (story.resume ?? []).prefix(2)).joined(separator: " ").prefix(900)
        let outletComparison = story.articles.prefix(5).map { "- \($0.source.name) [\($0.source.bias.label)]: \($0.title)" }.joined(separator: "\n")
        let literatureLines = works.prefix(6).map { w in
            "- [\(w.tier.badge) | \(w.discipline) | cited \(w.citationCount)] \(w.authors) (\(w.year.map(String.init) ?? "n.d.")): \"\(w.title)\" — \(w.keyFinding)"
        }.joined(separator: "\n")

        let session = LanguageModelSession(
            instructions: """
            You are an academic research analyst confronting news media framing against peer-reviewed studies, meta-analyses, reports, and scholarly books.
            Never just repeat the news summary or output generic filler. Directly confront what media headlines assume against what the retrieved papers empirically demonstrate, citing authors like (Author, Year). \(langHint)
            """
        )

        let prompt = """
        Core Subject: \(plan.subjectLabel)
        Core Question: \(plan.coreQuestion)
        News Story: \(mediaText)

        Outlets Covering It:
        \(outletComparison)

        Retrieved Academic Literature:
        \(literatureLines)

        Confront the media stance with the retrieved literature, state whether evidence supports, nuances, contests, or contradicts the headlines, and list 3 sharp, non-generic insights drawn directly from these findings.
        """

        do {
            let res = try await session.respond(to: prompt, generating: GeneratedConfrontation.self)
            let rawV = res.content.verdict.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let verdict = ResearchAlignmentVerdict(rawValue: rawV) ?? .nuanced
            let mediaStance = cleanWhitespace(res.content.mediaStanceSummary)
            let researchConsensus = cleanWhitespace(res.content.researchConsensusSummary)
            let nuances = [res.content.nuance1, res.content.nuance2, res.content.nuance3]
                .map { cleanWhitespace($0) }
                .filter { !$0.isEmpty }
            guard !mediaStance.isEmpty, !researchConsensus.isEmpty else { return nil }

            return ResearchConfrontationReport(
                storyId: story.id,
                subjectLabel: plan.subjectLabel,
                coreQuestion: plan.coreQuestion,
                researchQuery: plan.primaryQuery,
                verdict: verdict,
                mediaStanceSummary: mediaStance,
                researchConsensusSummary: researchConsensus,
                nuancesAndOmissions: nuances,
                works: works,
                isAIGenerated: true,
                generatedAt: EditorialDateParser.isoString(from: Date())
            )
        } catch {
            return nil
        }
    }
    #endif

    private func buildDeterministicReport(story: StoryItem, plan: ResearchPlan, works: [AcademicWorkItem]) -> ResearchConfrontationReport {
        let isFr = story.region == "fr"

        let leftArt = story.articles.first { $0.source.bias.bucket == .left }
        let rightArt = story.articles.first { $0.source.bias.bucket == .right }
        let loadedWords = story.framingComparison?.items.flatMap(\.highlightedTerms) ?? []

        let mediaStanceSummary: String
        if let l = leftArt, let r = rightArt {
            mediaStanceSummary = isFr
                ? "Les médias traitent ce fait à travers des angles contrastés — de \(l.source.name) (« \(l.title) ») à \(r.source.name) (« \(r.title) ») — autour d’un événement immédiat plus que de ses mécanismes structurels."
                : "Media coverage frames the event through competing lenses—from \(l.source.name) (“\(l.title)”) to \(r.source.name) (“\(r.title)”)—focusing on immediate developments rather than structural evidence."
        } else if !loadedWords.isEmpty {
            let vocab = Array(Set(loadedWords)).prefix(3).joined(separator: ", ")
            mediaStanceSummary = isFr
                ? "\(story.leadSource.name) adopte un cadrage événementiel appuyé par des termes saillants (\(vocab)), en posant implicitement la question : \(plan.coreQuestion)"
                : "\(story.leadSource.name) frames this development with charged emphasis (\(vocab)), implicitly raising the empirical test: \(plan.coreQuestion)"
        } else {
            mediaStanceSummary = isFr
                ? "Le traitement mené par \(story.leadSource.name) (« \(story.title) ») reste factuel sur l’événement immédiat, sans trancher la question de fond : \(plan.coreQuestion)"
                : "Coverage led by \(story.leadSource.name) reports the immediate facts (“\(story.title)”) without testing the underlying mechanism: \(plan.coreQuestion)"
        }

        let topWorks = Array(works.prefix(3))
        let citedFragments = topWorks.map { w -> String in
            let firstAuthor = w.authors.components(separatedBy: ",").first ?? w.authors
            let yearLabel = w.year.map(String.init) ?? "n.d."
            return "(\(firstAuthor), \(yearLabel)): \(w.keyFinding)"
        }

        let researchConsensusSummary = (isFr
            ? "Face à l’angle médiatique sur « \(plan.subjectLabel) », les \(works.count) travaux retenus indiquent — "
            : "Testing this coverage against \(works.count) studies and books on \(plan.subjectLabel) — ") + citedFragments.joined(separator: " ")

        let mediaAlarmist = !loadedWords.isEmpty
        let literatureText = works.map { "\($0.title) \($0.keyFinding)" }.joined(separator: " ").lowercased()
        let caveatCues = ["mixed", "modest", "little evidence", "no significant", "depends", "heterogeneous", "however", "trade-off", "ambiguous", "fail to", "limited"]
        let hasCaveats = caveatCues.contains { literatureText.contains($0) }
        let verdict: ResearchAlignmentVerdict = (mediaAlarmist && hasCaveats) ? .overstated : (hasCaveats ? .nuanced : (works.contains(where: { $0.tier == .metaAnalysis }) ? .supported : .nuanced))

        var nuances: [String] = []
        if let insight = plan.domainInsight {
            nuances.append(insight)
        }
        if let studyWithCondition = works.first(where: { w in
            let low = w.keyFinding.lowercased()
            return low.contains("however") || low.contains("depend") || low.contains("not ") || low.contains("limit") || low.contains("risk")
        }) ?? works.first {
            let auth = studyWithCondition.authors.components(separatedBy: ",").first ?? studyWithCondition.authors
            let yr = studyWithCondition.year.map(String.init) ?? "n.d."
            nuances.append(isFr
                ? "Point d’appui empirique (\(auth), \(yr)) : \(studyWithCondition.keyFinding)"
                : "Key empirical benchmark (\(auth), \(yr)): \(studyWithCondition.keyFinding)")
        }
        let maxCited = works.max(by: { $0.citationCount < $1.citationCount })
        let bookWork = works.first(where: { $0.tier == .scholarlyBook })
        if let b = bookWork {
            nuances.append(isFr
                ? "Mise en perspective d’ouvrage : « \(b.title) » (\(b.authors)\(b.year.map { ", \($0)" } ?? "")) replace cet événement dans ses dynamiques de long terme."
                : "Longer-horizon perspective: “\(b.title)” (\(b.authors)\(b.year.map { ", \($0)" } ?? "")) situates this headline within structural institutional forces.")
        } else if let mc = maxCited, mc.citationCount > 0 {
            let auth = mc.authors.components(separatedBy: ",").first ?? mc.authors
            nuances.append(isFr
                ? "Référence la plus citée : \(auth) (\(mc.year.map(String.init) ?? "n.d."), \(mc.citationCount) citations) dans « \(mc.title) »."
                : "Highest-impact benchmark in this set: \(auth) (\(mc.year.map(String.init) ?? "n.d."), cited \(mc.citationCount) times) — “\(mc.title)”.")
        }

        return ResearchConfrontationReport(
            storyId: story.id,
            subjectLabel: plan.subjectLabel,
            coreQuestion: plan.coreQuestion,
            researchQuery: plan.primaryQuery,
            verdict: verdict,
            mediaStanceSummary: mediaStanceSummary,
            researchConsensusSummary: researchConsensusSummary,
            nuancesAndOmissions: Array(nuances.prefix(3)),
            works: works,
            isAIGenerated: false,
            generatedAt: EditorialDateParser.isoString(from: Date())
        )
    }

    private func authorsString(names: [String], totalCount: Int) -> String {
        if totalCount > names.count, let first = names.first {
            return "\(first) et al."
        }
        return names.joined(separator: ", ")
    }

    private func cleanSearchTerms(_ raw: String) -> String {
        raw.replacingOccurrences(of: ",", with: " ")
            .replacingOccurrences(of: #"["']"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func cleanWhitespace(_ str: String) -> String {
        str.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Disk Cache

    private func loadDiskCacheIfNeeded() {
        guard !hasLoadedDiskCache else { return }
        hasLoadedDiskCache = true
        guard let url = cacheFileURL(),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: ResearchConfrontationReport].self, from: data) else {
            return
        }
        memoryCache = decoded
    }

    private func saveDiskCache() {
        guard let url = cacheFileURL() else { return }
        if memoryCache.count > 60 {
            memoryCache = Dictionary(uniqueKeysWithValues: Array(memoryCache.prefix(45)))
        }
        if let data = try? JSONEncoder().encode(memoryCache) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func cacheFileURL() -> URL? {
        let fm = FileManager.default
        guard let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = base.appendingPathComponent("Sift", isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent("research_confrontation_v2.json")
    }
}
