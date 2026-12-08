import Foundation
import SwiftUI

enum FeedbackCategory: String, CaseIterable, Identifiable {
    case bug
    case feature
    case content
    case ux
    case other

    var id: String { rawValue }

    func label(isFrench: Bool) -> String {
        switch self {
        case .bug: return isFrench ? "Bug" : "Bug"
        case .feature: return isFrench ? "Idée / Fonctionnalité" : "Feature Idea"
        case .content: return isFrench ? "Contenu / Biais" : "Content / Bias"
        case .ux: return isFrench ? "UX / Design" : "UX / UI"
        case .other: return isFrench ? "Autre" : "Other"
        }
    }
}

struct FeedbackContext: Identifiable, Equatable {
    let id: String
    let type: String
    let title: String
}

enum TelemetryConfig {
    /// Set this to your deployed Cloudflare Worker URL (e.g. "https://sift-telemetry.your-subdomain.workers.dev").
    /// Leave empty or unreachable to fall back gracefully to GitHub Issues for tickets.
    static let workerBaseURL = "https://script.google.com/macros/s/AKfycbzcI1yCwDMknFXjF8XY2jwzZIMHOeApxgUVjDDrOqRgXMixL_WAIPHV4qZBTz-FDvzl/exec"
    static let githubIssuesNewURL = "https://github.com/xeroxprv/Sift/issues/new"
}

enum TelemetryService {
    private static let anonIdKey = "sift.anonInstallId.v1"
    private static let lastPingDateKey = "sift.lastPingDate.v1"

    static var anonId: String {
        if let existing = UserDefaults.standard.string(forKey: anonIdKey), !existing.isEmpty {
            return existing
        }
        let created = UUID().uuidString
        UserDefaults.standard.set(created, forKey: anonIdKey)
        return created
    }

    static func recordDailyActivePingIfNeeded() {
        let base = TelemetryConfig.workerBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let pingURLString = base.contains("script.google.com") ? base : "\(base)/ping"
        guard !base.isEmpty, let url = URL(string: pingURLString) else { return }

        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .iso8601)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        let todayUTC = formatter.string(from: Date())

        if UserDefaults.standard.string(forKey: lastPingDateKey) == todayUTC {
            return
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.5"
        let payload: [String: String] = [
            "anonId": anonId,
            "platform": "ios",
            "appVersion": version
        ]
        req.httpBody = try? JSONEncoder().encode(payload)

        Task.detached(priority: .utility) {
            do {
                let (_, response) = try await URLSession.shared.data(for: req)
                if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    UserDefaults.standard.set(todayUTC, forKey: lastPingDateKey)
                }
            } catch {
                // Silent fail — telemetry must never interrupt reading.
            }
        }
    }
}

enum FeedbackService {
    struct TicketResult {
        let issueNumber: Int?
        let issueURL: String?
        let savedToSheet: Bool
        let usedFallbackURL: URL?
    }

    static func submitTicket(
        category: FeedbackCategory,
        title: String,
        message: String,
        contact: String,
        language: String,
        context: FeedbackContext?
    ) async throws -> TicketResult {
        let trimmedBase = TelemetryConfig.workerBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.5"

        let endpointString = trimmedBase.contains("script.google.com") ? trimmedBase : "\(trimmedBase)/ticket"
        if !trimmedBase.isEmpty, let endpoint = URL(string: endpointString) {
            var req = URLRequest(url: endpoint)
            req.httpMethod = "POST"
            req.timeoutInterval = 12
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")

            var payload: [String: String] = [
                "category": category.rawValue,
                "title": title,
                "message": message,
                "platform": "ios",
                "appVersion": version,
                "language": language,
                "contact": contact
            ]
            if let context {
                payload["contextType"] = context.type
                payload["contextTitle"] = context.title
                payload["contextId"] = context.id
            }

            req.httpBody = try JSONEncoder().encode(payload)
            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                let decoded = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
                return TicketResult(
                    issueNumber: decoded["issueNumber"] as? Int,
                    issueURL: decoded["issueUrl"] as? String,
                    savedToSheet: (decoded["savedToSheet"] as? Bool) ?? (decoded["ok"] as? Bool ?? false),
                    usedFallbackURL: nil
                )
            }
        }

        // Graceful fallback: pre-filled GitHub Issue URL
        var comps = URLComponents(string: TelemetryConfig.githubIssuesNewURL)
        let prefix = "[\(category.rawValue.uppercased())]"
        let issueTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "\(prefix) \(message.prefix(64))"
            : "\(prefix) \(title)"
        var bodyLines = [message, "", "---", "Platform: iOS \(version)"]
        if let context {
            bodyLines.append("Context: \(context.type) — \(context.title) (\(context.id))")
        }
        if !contact.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            bodyLines.append("Contact: \(contact)")
        }
        comps?.queryItems = [
            URLQueryItem(name: "title", value: issueTitle),
            URLQueryItem(name: "body", value: bodyLines.joined(separator: "\n")),
            URLQueryItem(name: "labels", value: "feedback,ios,\(category.rawValue)")
        ]
        return TicketResult(issueNumber: nil, issueURL: nil, savedToSheet: false, usedFallbackURL: comps?.url)
    }
}

struct FeedbackSheet: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    let context: FeedbackContext?

    @State private var category: FeedbackCategory = .feature
    @State private var title: String = ""
    @State private var message: String = ""
    @State private var contact: String = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var submittedResult: FeedbackService.TicketResult?

    init(context: FeedbackContext? = nil) {
        self.context = context
    }

    private var isFrench: Bool { store.appLanguage == .fr }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(store.t(
                        "Report a bug, suggest a feature, or flag a source correction.",
                        "Signalez un bug, proposez une idée ou corrigez une information."
                    ))
                    .font(EditorialTheme.caption())
                    .foregroundStyle(EditorialTheme.secondaryInk)

                    if let context {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(store.t("ATTACHED CONTEXT", "CONTEXTE JOINT"))
                                .font(EditorialTheme.metaLabel())
                                .tracking(1.1)
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                            Text("\(context.type.uppercased()) · \(context.title)")
                                .font(EditorialTheme.caption())
                                .foregroundStyle(EditorialTheme.ink)
                                .lineLimit(2)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EditorialTheme.elevatedSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text(store.t("CATEGORY", "CATÉGORIE"))
                            .font(EditorialTheme.metaLabel())
                            .tracking(1.1)
                            .foregroundStyle(EditorialTheme.tertiaryInk)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(FeedbackCategory.allCases) { item in
                                    let active = category == item
                                    Button {
                                        withAnimation(EditorialMotion.spring) {
                                            category = item
                                        }
                                    } label: {
                                        HStack(spacing: 5) {
                                            if active {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 10.5, weight: .bold))
                                            }
                                            Text(item.label(isFrench: isFrench))
                                                .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                                        }
                                        .foregroundStyle(active ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
                                        .padding(.horizontal, 13)
                                        .padding(.vertical, 7.5)
                                        .background(active ? EditorialTheme.ink : EditorialTheme.elevatedSurface)
                                        .clipShape(Capsule())
                                        .overlay(
                                            Capsule()
                                                .stroke(active ? EditorialTheme.ink : EditorialTheme.hairline, lineWidth: 0.7)
                                        )
                                        .contentShape(Capsule())
                                    }
                                    .buttonStyle(EditorialPressButtonStyle())
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.t("SUBJECT (OPTIONAL)", "OBJET (OPTIONNEL)"))
                            .font(EditorialTheme.metaLabel())
                            .tracking(1.1)
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                        TextField(
                            store.t("Short summary…", "Résumé court…"),
                            text: $title
                        )
                        .font(EditorialTheme.bodyCopy())
                        .padding(12)
                        .background(EditorialTheme.elevatedSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.t("YOUR FEEDBACK", "VOTRE AVIS / SIGNALEMENT"))
                            .font(EditorialTheme.metaLabel())
                            .tracking(1.1)
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                        TextEditor(text: $message)
                            .font(EditorialTheme.bodyCopy())
                            .frame(minHeight: 130)
                            .padding(8)
                            .scrollContentBackground(.hidden)
                            .background(EditorialTheme.elevatedSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.t("CONTACT (OPTIONAL)", "CONTACT (OPTIONNEL)"))
                            .font(EditorialTheme.metaLabel())
                            .tracking(1.1)
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                        TextField(
                            store.t("Email or @handle if you want a reply", "Email ou @pseudo pour une réponse"),
                            text: $contact
                        )
                        .font(EditorialTheme.bodyCopy())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(12)
                        .background(EditorialTheme.elevatedSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(EditorialTheme.caption())
                            .foregroundStyle(EditorialTheme.biasRight)
                    }

                    if let result = submittedResult {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(
                                result.issueNumber != nil
                                    ? store.t("Ticket #\(result.issueNumber!) created. Thank you!", "Ticket #\(result.issueNumber!) créé. Merci !")
                                    : (result.savedToSheet
                                        ? store.t("Ticket sent! Thank you for your feedback.", "Ticket envoyé ! Merci pour votre retour.")
                                        : store.t("Ready to submit on GitHub!", "Prêt à être envoyé sur GitHub !"))
                            )
                            .font(EditorialTheme.caption())
                            .fontWeight(.semibold)
                            .foregroundStyle(EditorialTheme.ink)

                            if let fallback = result.usedFallbackURL {
                                Button {
                                    openURL(fallback)
                                } label: {
                                    Label(store.t("Open pre-filled GitHub ticket", "Ouvrir le ticket pré-rempli sur GitHub"), systemImage: "arrow.up.right.square")
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(EditorialTheme.canvas)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 11)
                                        .background(EditorialTheme.ink)
                                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EditorialTheme.elevatedSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    Button {
                        submit()
                    } label: {
                        HStack {
                            if isSubmitting {
                                ProgressView()
                                    .tint(EditorialTheme.canvas)
                            }
                            Text(store.t("Send Ticket", "Envoyer le ticket"))
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundStyle(EditorialTheme.canvas)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(isSubmitting ? EditorialTheme.tertiaryInk : EditorialTheme.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(isSubmitting)
                }
                .padding(20)
            }
            .background(EditorialTheme.canvas.ignoresSafeArea())
            .navigationTitle(store.t("Feedback & Ticket", "Avis & Ticket"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(store.t("Close", "Fermer")) {
                        dismiss()
                    }
                }
            }
        }
    }

    private func submit() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedMessage = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedMessage.isEmpty || !trimmedTitle.isEmpty else {
            errorMessage = store.t(
                "Please write a short message before sending.",
                "Veuillez écrire un court message avant d’envoyer."
            )
            return
        }
        guard trimmedMessage.count >= 3 || !trimmedTitle.isEmpty else {
            errorMessage = store.t(
                "Please add a bit more detail (at least 3 characters).",
                "Veuillez préciser votre message (au moins 3 caractères)."
            )
            return
        }

        isSubmitting = true
        errorMessage = nil
        submittedResult = nil
        Task { @MainActor in
            do {
                let res = try await FeedbackService.submitTicket(
                    category: category,
                    title: trimmedTitle,
                    message: trimmedMessage.isEmpty ? trimmedTitle : trimmedMessage,
                    contact: contact,
                    language: store.appLanguage.rawValue,
                    context: context
                )
                submittedResult = res
                if res.issueNumber != nil || res.savedToSheet {
                    title = ""
                    message = ""
                } else if let fallback = res.usedFallbackURL {
                    openURL(fallback)
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            isSubmitting = false
        }
    }
}
