import Foundation
import UserNotifications

@MainActor
final class NotificationService: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()
    static let morningBriefNotificationID = "sift.morningBrief.daily"

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

    private weak var store: NewsStore?
    private let center = UNUserNotificationCenter.current()

    private override init() {
        super.init()
    }

    func configure(store: NewsStore) {
        self.store = store
        center.delegate = self
        Task {
            await refreshAuthorizationStatus()
        }
    }

    func refreshAuthorizationStatus() async {
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            await refreshAuthorizationStatus()
            return granted
        } catch {
            await refreshAuthorizationStatus()
            return false
        }
    }

    @discardableResult
    func scheduleMorningBrief(hour: Int, minute: Int, storyCount: Int) async -> Bool {
        var settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus

        if settings.authorizationStatus == .notDetermined {
            let granted = await requestAuthorization()
            if !granted {
                return false
            }
            settings = await center.notificationSettings()
            authorizationStatus = settings.authorizationStatus
        }

        let isAuthorized = settings.authorizationStatus == .authorized
            || settings.authorizationStatus == .provisional
            || settings.authorizationStatus == .ephemeral
        guard isAuthorized else {
            return false
        }

        center.removePendingNotificationRequests(withIdentifiers: [Self.morningBriefNotificationID])

        let clampedCount = min(10, max(5, storyCount))
        let content = UNMutableNotificationContent()
        content.title = "Your Morning Brief is ready"
        content.body = "\(clampedCount) curated stories waiting for you."
        content.sound = .default
        content.userInfo = ["deepLink": "sift://brief"]

        var components = DateComponents()
        components.hour = min(23, max(0, hour))
        components.minute = min(59, max(0, minute))

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(
            identifier: Self.morningBriefNotificationID,
            content: content,
            trigger: trigger
        )

        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    func cancelMorningBrief() {
        center.removePendingNotificationRequests(withIdentifiers: [Self.morningBriefNotificationID])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let deepLink = response.notification.request.content.userInfo["deepLink"] as? String ?? "sift://brief"
        Task { @MainActor in
            if let url = URL(string: deepLink) {
                self.store?.handleDeepLink(url)
            } else {
                self.store?.showMorningBriefFromLink = true
            }
        }
        completionHandler()
    }
}
