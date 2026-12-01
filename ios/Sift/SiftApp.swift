import SwiftUI

@main
struct SiftApp: App {
    @StateObject private var store: NewsStore

    init() {
        let newsStore = NewsStore()
        _store = StateObject(wrappedValue: newsStore)
        NotificationService.shared.configure(store: newsStore)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .tint(EditorialTheme.ink)
                .onOpenURL { url in
                    store.handleDeepLink(url)
                }
        }
    }
}
