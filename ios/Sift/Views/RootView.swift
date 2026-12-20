import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: NewsStore
    @AppStorage("sift.hasCompletedOnboarding.v1") private var hasCompletedOnboarding = false
    @AppStorage("sift.seenUpdate.1.5") private var hasSeenV15 = false
    @AppStorage("sift.appOpenCount.v1") private var appOpenCount = 0
    @State private var hasCountedLaunch = false
    @State private var selectedTab: Tab = .today
    @State private var showingOnboarding = false
    @State private var showingWhatsNew = false

    enum Tab {
        case today
        case politics
        case saved
        case search
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            FeedView()
                .tabItem {
                    Label(store.t("Today", "À la une"), systemImage: "newspaper")
                }
                .tag(Tab.today)

            PoliticsView()
                .tabItem {
                    Label(store.t("Politics", "Politique"), systemImage: "building.columns")
                }
                .tag(Tab.politics)

            SavedView()
                .tabItem {
                    Label(store.t("Saved", "Enregistrés"), systemImage: "bookmark")
                }
                .tag(Tab.saved)

            SearchView()
                .tabItem {
                    Label(store.t("Search", "Recherche"), systemImage: "magnifyingglass")
                }
                .tag(Tab.search)
        }
        .tint(EditorialTheme.ink)
        .onAppear {
            TelemetryService.recordDailyActivePingIfNeeded()
            if !hasCountedLaunch {
                hasCountedLaunch = true
                appOpenCount += 1
            }
            guard !store.showMorningBriefFromLink && store.deepLinkedStory == nil else { return }
            if hasCompletedOnboarding && !hasSeenV15 {
                showingWhatsNew = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .siftReplayOnboardingTour)) { _ in
            showingWhatsNew = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                showingOnboarding = true
            }
        }
        .onChange(of: store.deepLinkedStory) { _, newValue in
            if newValue != nil {
                selectedTab = .today
            }
        }
        .onChange(of: store.showMorningBriefFromLink) { _, newValue in
            if newValue {
                selectedTab = .today
            }
        }
        .fullScreenCover(isPresented: $showingOnboarding) {
            OnboardingTourView {
                hasCompletedOnboarding = true
                hasSeenV15 = true
                showingOnboarding = false
            }
        }
        .sheet(isPresented: $showingWhatsNew, onDismiss: {
            hasSeenV15 = true
        }) {
            WhatsNewSheet {
                hasSeenV15 = true
                showingWhatsNew = false
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }
}

private struct WhatsNewItem: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let detail: String
}

private struct WhatsNewSheet: View {
    @EnvironmentObject private var store: NewsStore
    let onContinue: () -> Void

    private var items: [WhatsNewItem] {
        [
            WhatsNewItem(
                icon: "building.columns",
                title: store.t("Interactive National Assembly Hemicycle", "Hémicycle interactif de l’Assemblée nationale"),
                detail: store.t(
                    "Explore all 12 French parties ordered by Conseil d’État classification with 144 full untruncated proposals from Votons 2027.",
                    "Explorez les 12 partis classés selon le Conseil d’État avec 144 mesures complètes sourcées sur Votons 2027."
                )
            ),
            WhatsNewItem(
                icon: "arrow.left.arrow.right",
                title: store.t("1v1 Comparator, Bookmarks & Scorecards", "Comparateur 1v1, Favoris & Jauges de faisabilité"),
                detail: store.t(
                    "Compare two parties side-by-side by theme, save your favorite proposals, and scan Budget, Legal/EU, and Timeline pills.",
                    "Comparez deux partis côte à côte par thème, enregistrez vos mesures favorites et consultez les jauges Budget, Cadre légal & UE et Horizon."
                )
            ),
            WhatsNewItem(
                icon: "books.vertical.fill",
                title: store.t("6 Economic & Policy Thinkers", "6 Penseurs & Recherche économique"),
                detail: store.t(
                    "Horizontal dossier carousel featuring Jason Hickel, Thomas Piketty, Gabriel Zucman, Jean Tirole, Esther Duflo, and Philippe Aghion.",
                    "Carrousel de dossiers complets : Jason Hickel, Thomas Piketty, Gabriel Zucman, Jean Tirole, Esther Duflo et Philippe Aghion."
                )
            ),
            WhatsNewItem(
                icon: "info.circle",
                title: store.t("Recalibrated Media Grid & Case-by-Case (i)", "Grille médias recalibrée & Popup (i) au cas par cas"),
                detail: store.t(
                    "Updated French media placements plus an (i) button on every article and Morning Brief card explaining why it’s placed where it is.",
                    "Positionnements médias FR affinés et bouton (i) sur chaque article et Morning Brief détaillant le classement au cas par cas, l’actionnariat et la méthodologie."
                )
            ),
            WhatsNewItem(
                icon: "hand.tap",
                title: store.t("Fluid Morning Brief Swipe", "Morning Brief plus fluide"),
                detail: store.t(
                    "120Hz paged horizontal swipe and edge-tap navigation across your curated Morning Brief stories.",
                    "Navigation fluide par swipe horizontal et tap sur les bords dans le Morning Brief."
                )
            )
        ]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(store.t("SIFT · V1.5 UPDATE", "SIFT · MISE À JOUR V1.5"))
                                .font(EditorialTheme.metaLabel())
                                .tracking(1.4)
                                .foregroundStyle(EditorialTheme.secondaryInk)

                            Text(store.t("What’s New in Sift 1.5", "Les nouveautés de Sift 1.5"))
                                .font(.system(size: 28, weight: .bold, design: .serif))
                                .foregroundStyle(EditorialTheme.ink)
                        }
                        .padding(.top, 8)

                        VStack(alignment: .leading, spacing: 18) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                                HStack(alignment: .top, spacing: 14) {
                                    Image(systemName: item.icon)
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundStyle(EditorialTheme.ink)
                                        .frame(width: 28, height: 28)
                                        .background(EditorialTheme.elevatedSurface)
                                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                                        )

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.title)
                                            .font(.system(size: 15.5, weight: .semibold, design: .serif))
                                            .foregroundStyle(EditorialTheme.ink)
                                            .fixedSize(horizontal: false, vertical: true)

                                        Text(item.detail)
                                            .font(.system(size: 13.5, weight: .regular))
                                            .foregroundStyle(EditorialTheme.secondaryInk)
                                            .lineSpacing(3)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }

                                if idx < items.count - 1 {
                                    Divider()
                                        .overlay(EditorialTheme.hairline)
                                }
                            }
                        }
                        .padding(16)
                        .background(EditorialTheme.elevatedSurface.opacity(0.65))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                        )
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }

                VStack(spacing: 0) {
                    Divider()
                        .overlay(EditorialTheme.hairline)

                    Button(action: onContinue) {
                        Text("Continue")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(EditorialTheme.canvas)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(EditorialTheme.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                }
                .background(EditorialTheme.canvas)
            }
            .background(EditorialTheme.canvas.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        onContinue()
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                }
            }
        }
    }
}
