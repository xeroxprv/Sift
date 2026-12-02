import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: NewsStore
    @AppStorage("sift.hasCompletedOnboarding.v1") private var hasCompletedOnboarding = false
    @AppStorage("sift.seenUpdate.1.4") private var hasSeenV14 = false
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
            guard !store.showMorningBriefFromLink && store.deepLinkedStory == nil else { return }
            if !hasCompletedOnboarding {
                showingOnboarding = true
            } else if !hasSeenV14 {
                showingWhatsNew = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .siftReplayOnboardingTour)) { _ in
            showingWhatsNew = false
            showingOnboarding = true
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
                hasSeenV14 = true
                showingOnboarding = false
            }
        }
        .sheet(isPresented: $showingWhatsNew, onDismiss: {
            hasSeenV14 = true
        }) {
            WhatsNewSheet {
                hasSeenV14 = true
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
    let onContinue: () -> Void

    private let items: [WhatsNewItem] = [
        WhatsNewItem(
            icon: "hand.tap",
            title: "Instagram-Style Morning Brief",
            detail: "Tap the left or right edge—or swipe horizontally—to move between Morning Brief stories."
        ),
        WhatsNewItem(
            icon: "building.columns",
            title: "Votons 2027 & Compact Party Cards",
            detail: "Browse 12 French candidates with dedicated party pages, theme filters, and topic-matched academic studies."
        ),
        WhatsNewItem(
            icon: "books.vertical.fill",
            title: "3-Block Fact-Checking & Varied Research",
            detail: "Separate Empirical Data, Supporting Studies, and Counter-Evidence across Piketty, CEPII, OFCE, ADEME & Jason Hickel."
        ),
        WhatsNewItem(
            icon: "globe",
            title: "Editorial UI Polish & EN/FR Toggle",
            detail: "Refined spacing, cleaner reading typography, and an instant English / Français switch in Settings."
        )
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("SIFT · V1.4 UPDATE")
                                .font(EditorialTheme.metaLabel())
                                .tracking(1.4)
                                .foregroundStyle(EditorialTheme.secondaryInk)

                            Text("What’s New in Sift")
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
