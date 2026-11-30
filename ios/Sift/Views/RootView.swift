import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: NewsStore
    @State private var selectedTab: Tab = .today

    enum Tab {
        case today
        case saved
        case search
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            FeedView()
                .tabItem {
                    Label("Today", systemImage: "newspaper")
                }
                .tag(Tab.today)

            SavedView()
                .tabItem {
                    Label("Saved", systemImage: "bookmark")
                }
                .tag(Tab.saved)

            SearchView()
                .tabItem {
                    Label("Search", systemImage: "magnifyingglass")
                }
                .tag(Tab.search)
        }
        .tint(EditorialTheme.ink)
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
    }
}
