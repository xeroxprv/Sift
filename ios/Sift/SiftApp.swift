import SwiftUI

@main
struct SiftApp: App {
    @StateObject private var store = NewsStore()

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
