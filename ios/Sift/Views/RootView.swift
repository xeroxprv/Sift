import SwiftUI

struct RootView: View {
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
    }
}
