import SwiftUI

struct SettingsSheet: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingVisionGuide = false
    @State private var newFollowedKeyword = ""
    @State private var newMutedKeyword = ""

    private var reminderTimeBinding: Binding<Date> {
        Binding<Date>(
            get: {
                var components = DateComponents()
                components.hour = store.morningBriefReminderHour
                components.minute = store.morningBriefReminderMinute
                return Calendar.current.date(from: components) ?? Date()
            },
            set: { newDate in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                store.morningBriefReminderHour = comps.hour ?? 8
                store.morningBriefReminderMinute = comps.minute ?? 0
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(store.t("App Language", "Langue de l’application")) {
                    Picker(store.t("Language", "Langue"), selection: $store.appLanguage) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(store.t("Preferred Topics", "Thèmes préférés"))
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(EditorialTheme.ink)
                            Spacer()
                            if store.preferredCategories.isEmpty {
                                Text(store.t("All topics", "Tous les thèmes"))
                                    .font(.system(size: 12))
                                    .foregroundStyle(EditorialTheme.tertiaryInk)
                            }
                        }

                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 84), spacing: 8)],
                            alignment: .leading,
                            spacing: 8
                        ) {
                            ForEach(NewsCategory.allCases) { category in
                                let isSelected = store.preferredCategories.contains(category)
                                Button {
                                    let toggleAction = {
                                        if isSelected {
                                            store.preferredCategories.remove(category)
                                        } else {
                                            store.preferredCategories.insert(category)
                                        }
                                    }
                                    if reduceMotion {
                                        toggleAction()
                                    } else {
                                        withAnimation(EditorialMotion.spring) {
                                            toggleAction()
                                        }
                                    }
                                } label: {
                                    Text(category.displayName)
                                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                                        .foregroundStyle(isSelected ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
                                        .frame(maxWidth: .infinity)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 7)
                                        .background(isSelected ? EditorialTheme.ink : EditorialTheme.elevatedSurface)
                                        .clipShape(Capsule())
                                        .overlay(
                                            Capsule().stroke(EditorialTheme.hairline, lineWidth: isSelected ? 0 : 0.5)
                                        )
                                }
                                .buttonStyle(EditorialPressButtonStyle())
                            }
                        }
                    }
                    .padding(.vertical, 4)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(store.t("Followed Keywords", "Mots-clés suivis"))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(EditorialTheme.ink)

                        HStack(spacing: 8) {
                            TextField(store.t("e.g. AI, ECB, climate…", "ex. IA, BCE, climat…"), text: $newFollowedKeyword)
                                .font(.system(size: 14))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .submitLabel(.done)
                                .onSubmit { commitFollowedKeyword() }

                            Button(store.t("Add", "Ajouter")) {
                                commitFollowedKeyword()
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .disabled(newFollowedKeyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }

                        if !store.followedKeywords.isEmpty {
                            keywordPillStrip(
                                keywords: store.followedKeywords,
                                tint: EditorialTheme.ink,
                                onRemove: { keyword in
                                    if reduceMotion {
                                        store.removeFollowedKeyword(keyword)
                                    } else {
                                        withAnimation(EditorialMotion.spring) {
                                            store.removeFollowedKeyword(keyword)
                                        }
                                    }
                                }
                            )
                        }
                    }
                    .padding(.vertical, 4)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(store.t("Muted Keywords", "Mots-clés masqués"))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(EditorialTheme.ink)

                        HStack(spacing: 8) {
                            TextField(store.t("Hide stories mentioning…", "Masquer les articles contenant…"), text: $newMutedKeyword)
                                .font(.system(size: 14))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .submitLabel(.done)
                                .onSubmit { commitMutedKeyword() }

                            Button(store.t("Add", "Ajouter")) {
                                commitMutedKeyword()
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .disabled(newMutedKeyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }

                        if !store.mutedKeywords.isEmpty {
                            keywordPillStrip(
                                keywords: store.mutedKeywords,
                                tint: EditorialTheme.biasRight,
                                onRemove: { keyword in
                                    if reduceMotion {
                                        store.removeMutedKeyword(keyword)
                                    } else {
                                        withAnimation(EditorialMotion.spring) {
                                            store.removeMutedKeyword(keyword)
                                        }
                                    }
                                }
                            )
                        }
                    }
                    .padding(.vertical, 4)

                    Stepper(value: $store.morningBriefLength, in: 5...10) {
                        HStack {
                            Text(store.t("Morning Brief length", "Longueur du Morning Brief"))
                            Spacer()
                            Text(store.t("\(store.morningBriefLength) stories", "\(store.morningBriefLength) articles"))
                                .foregroundStyle(EditorialTheme.secondaryInk)
                                .monospacedDigit()
                        }
                    }

                    Toggle(store.t("Daily Morning Brief reminder", "Rappel quotidien Morning Brief"), isOn: $store.morningBriefReminderEnabled)

                    if store.morningBriefReminderEnabled {
                        DatePicker(
                            store.t("Reminder time", "Heure du rappel"),
                            selection: reminderTimeBinding,
                            displayedComponents: .hourAndMinute
                        )
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                    }
                } header: {
                    Text(store.t("Feed & Morning Brief", "Fil & Morning Brief"))
                } footer: {
                    Text(store.t("Preferred topics and followed keywords boost matching stories in your feed and Morning Brief. Muted keywords hide matching stories.", "Les thèmes préférés et mots-clés suivis mettent en avant les articles correspondants. Les mots-clés masqués les filtrent."))
                }

                Section(store.t("Reading Experience", "Lecture")) {
                    Toggle(store.t("Subtle bias indicator in feed", "Indicateur de biais discret"), isOn: $store.showBiasInFeed)
                    Toggle(store.t("Open articles in Reader Mode", "Ouvrir en mode Lecteur"), isOn: $store.openInReaderMode)
                    Toggle(store.t("Include French sources", "Inclure les sources françaises"), isOn: $store.includeFrenchNews)
                    Button(store.t("Left, Center & Right Guide", "Guide Gauche, Centre & Droite")) {
                        showingVisionGuide = true
                    }
                    Button(store.t("Replay Welcome Tour", "Revoir la présentation")) {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            NotificationCenter.default.post(name: .siftReplayOnboardingTour, object: nil)
                        }
                    }
                }

                Section {
                    TextField(
                        "https://<username>.github.io/<repo>/feed.json",
                        text: $store.cloudFeedURL
                    )
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                    if !store.cloudFeedURL.isEmpty {
                        Button(store.t("Use On-Device Live RSS", "Utiliser le RSS local")) {
                            store.cloudFeedURL = ""
                        }
                    }
                } header: {
                    Text(store.t("Optional Cloud Pipeline", "Pipeline Cloud (optionnel)"))
                } footer: {
                    Text(store.t("Leave blank to fetch and cluster live RSS directly on your iPhone. Paste your GitHub Pages feed.json URL to use cloud clustering & Gemini summaries.", "Laissez vide pour récupérer les flux RSS sur l’iPhone, ou collez l’URL feed.json GitHub Pages."))
                }

                Section(store.t("Feed Status", "État du flux")) {
                    LabeledContent(store.t("Stories loaded", "Articles chargés"), value: "\(store.stories.count)")
                    if !store.generatedAt.isEmpty {
                        LabeledContent(store.t("Last updated", "Dernière mise à jour"), value: EditorialDateParser.relativeString(from: store.generatedAt))
                    }
                    Button(store.t("Refresh Now", "Actualiser")) {
                        Task {
                            await store.refresh()
                        }
                    }
                }
            }
            .animation(reduceMotion ? .none : EditorialMotion.spring, value: store.morningBriefReminderEnabled)
            .navigationTitle(store.t("Settings", "Réglages"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(store.t("Done", "OK")) {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showingVisionGuide) {
                VisionGuideSheet()
            }
        }
    }

    private func commitFollowedKeyword() {
        let trimmed = newFollowedKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if reduceMotion {
            store.addFollowedKeyword(trimmed)
        } else {
            withAnimation(EditorialMotion.spring) {
                store.addFollowedKeyword(trimmed)
            }
        }
        newFollowedKeyword = ""
    }

    private func commitMutedKeyword() {
        let trimmed = newMutedKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if reduceMotion {
            store.addMutedKeyword(trimmed)
        } else {
            withAnimation(EditorialMotion.spring) {
                store.addMutedKeyword(trimmed)
            }
        }
        newMutedKeyword = ""
    }

    private func keywordPillStrip(
        keywords: [String],
        tint: Color,
        onRemove: @escaping (String) -> Void
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(keywords, id: \.self) { keyword in
                    Button {
                        onRemove(keyword)
                    } label: {
                        HStack(spacing: 4) {
                            Text(keyword)
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                            Image(systemName: "xmark")
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                        .foregroundStyle(tint)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(tint.opacity(0.10))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                }
            }
        }
    }
}
