import SwiftUI

struct SettingsSheet: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var languageNamespace

    @State private var showingVisionGuide = false
    @State private var showingUpdateHistory = false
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
                // MARK: Language
                Section {
                    languageControl
                        .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                        .listRowBackground(EditorialTheme.elevatedSurface)
                } header: {
                    editorialSectionHeader(store.t("App Language", "Langue de l’application"))
                }

                // MARK: Morning Brief
                Section {
                    morningBriefLengthRow
                        .listRowBackground(EditorialTheme.elevatedSurface)
                        .listRowSeparatorTint(EditorialTheme.hairline)

                    Toggle(isOn: $store.morningBriefReminderEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.t("Daily Morning Brief reminder", "Rappel quotidien Morning Brief"))
                                .font(.system(size: 14.5, weight: .medium))
                                .foregroundStyle(EditorialTheme.ink)
                            Text(store.t("Quiet daily notification when your digest is ready", "Notification discrète chaque matin"))
                                .font(.system(size: 12))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                        }
                    }
                    .tint(EditorialTheme.ink)
                    .listRowBackground(EditorialTheme.elevatedSurface)
                    .listRowSeparatorTint(EditorialTheme.hairline)

                    if store.morningBriefReminderEnabled {
                        DatePicker(
                            store.t("Reminder time", "Heure du rappel"),
                            selection: reminderTimeBinding,
                            displayedComponents: .hourAndMinute
                        )
                        .font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(EditorialTheme.ink)
                        .tint(EditorialTheme.ink)
                        .listRowBackground(EditorialTheme.elevatedSurface)
                        .listRowSeparatorTint(EditorialTheme.hairline)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                    }
                } header: {
                    editorialSectionHeader(store.t("Morning Brief", "Morning Brief"))
                }

                // MARK: Feed Personalization
                Section {
                    preferredTopicsRow
                        .listRowBackground(EditorialTheme.elevatedSurface)
                        .listRowSeparatorTint(EditorialTheme.hairline)

                    keywordInputRow(
                        title: store.t("Followed Keywords", "Mots-clés suivis"),
                        placeholder: store.t("e.g. AI, ECB, climate…", "ex. IA, BCE, climat…"),
                        text: $newFollowedKeyword,
                        keywords: store.followedKeywords,
                        tint: EditorialTheme.ink,
                        pillIcon: "plus",
                        onAdd: commitFollowedKeyword,
                        onRemove: { keyword in
                            performMotion {
                                store.removeFollowedKeyword(keyword)
                            }
                        }
                    )
                    .listRowBackground(EditorialTheme.elevatedSurface)
                    .listRowSeparatorTint(EditorialTheme.hairline)

                    keywordInputRow(
                        title: store.t("Muted Keywords", "Mots-clés masqués"),
                        placeholder: store.t("Hide stories mentioning…", "Masquer les articles contenant…"),
                        text: $newMutedKeyword,
                        keywords: store.mutedKeywords,
                        tint: EditorialTheme.biasRight,
                        pillIcon: "eye.slash",
                        onAdd: commitMutedKeyword,
                        onRemove: { keyword in
                            performMotion {
                                store.removeMutedKeyword(keyword)
                            }
                        }
                    )
                    .listRowBackground(EditorialTheme.elevatedSurface)
                    .listRowSeparatorTint(EditorialTheme.hairline)
                } header: {
                    editorialSectionHeader(store.t("Feed Personalization", "Personnalisation du fil"))
                } footer: {
                    editorialSectionFooter(
                        store.t(
                            "Preferred topics and followed keywords boost matching stories in your feed and Morning Brief. Muted keywords hide matching stories.",
                            "Les thèmes préférés et mots-clés suivis mettent en avant les articles correspondants. Les mots-clés masqués les filtrent."
                        )
                    )
                }

                // MARK: Reading Experience
                Section {
                    Toggle(store.t("Subtle bias indicator in feed", "Indicateur de biais discret"), isOn: $store.showBiasInFeed)
                        .font(.system(size: 14.5))
                        .foregroundStyle(EditorialTheme.ink)
                        .tint(EditorialTheme.ink)
                        .listRowBackground(EditorialTheme.elevatedSurface)
                        .listRowSeparatorTint(EditorialTheme.hairline)

                    Toggle(store.t("Open articles in Reader Mode", "Ouvrir en mode Lecteur"), isOn: $store.openInReaderMode)
                        .font(.system(size: 14.5))
                        .foregroundStyle(EditorialTheme.ink)
                        .tint(EditorialTheme.ink)
                        .listRowBackground(EditorialTheme.elevatedSurface)
                        .listRowSeparatorTint(EditorialTheme.hairline)

                    Toggle(store.t("Include French sources", "Inclure les sources françaises"), isOn: $store.includeFrenchNews)
                        .font(.system(size: 14.5))
                        .foregroundStyle(EditorialTheme.ink)
                        .tint(EditorialTheme.ink)
                        .listRowBackground(EditorialTheme.elevatedSurface)
                        .listRowSeparatorTint(EditorialTheme.hairline)

                    Button {
                        showingVisionGuide = true
                    } label: {
                        HStack {
                            Label(
                                store.t("Left, Center & Right Guide", "Guide Gauche, Centre & Droite"),
                                systemImage: "scale.3d"
                            )
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundStyle(EditorialTheme.ink)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                        }
                    }
                    .listRowBackground(EditorialTheme.elevatedSurface)
                    .listRowSeparatorTint(EditorialTheme.hairline)

                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            NotificationCenter.default.post(name: .siftReplayOnboardingTour, object: nil)
                        }
                    } label: {
                        HStack {
                            Label(
                                store.t("Replay Welcome Tour", "Revoir la présentation"),
                                systemImage: "sparkles"
                            )
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundStyle(EditorialTheme.ink)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                        }
                    }
                    .listRowBackground(EditorialTheme.elevatedSurface)
                    .listRowSeparatorTint(EditorialTheme.hairline)

                    Button {
                        showingUpdateHistory = true
                    } label: {
                        HStack {
                            Label(
                                store.t("Update History · V1.5", "Historique des mises à jour · V1.5"),
                                systemImage: "clock.arrow.circlepath"
                            )
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundStyle(EditorialTheme.ink)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                        }
                    }
                    .listRowBackground(EditorialTheme.elevatedSurface)
                    .listRowSeparatorTint(EditorialTheme.hairline)
                } header: {
                    editorialSectionHeader(store.t("Reading Experience", "Lecture"))
                }

                // MARK: Optional Cloud Pipeline
                Section {
                    TextField(
                        "https://<username>.github.io/<repo>/feed.json",
                        text: $store.cloudFeedURL
                    )
                    .font(.system(size: 13.5))
                    .foregroundStyle(EditorialTheme.ink)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .listRowBackground(EditorialTheme.elevatedSurface)
                    .listRowSeparatorTint(EditorialTheme.hairline)

                    if !store.cloudFeedURL.isEmpty {
                        Button(store.t("Use On-Device Live RSS", "Utiliser le RSS local")) {
                            store.cloudFeedURL = ""
                        }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(EditorialTheme.biasRight)
                        .listRowBackground(EditorialTheme.elevatedSurface)
                        .listRowSeparatorTint(EditorialTheme.hairline)
                    }
                } header: {
                    editorialSectionHeader(store.t("Optional Cloud Pipeline", "Pipeline Cloud (optionnel)"))
                } footer: {
                    editorialSectionFooter(
                        store.t(
                            "Leave blank to fetch and cluster live RSS directly on your iPhone. Paste your GitHub Pages feed.json URL to use cloud clustering & Gemini summaries.",
                            "Laissez vide pour récupérer les flux RSS sur l’iPhone, ou collez l’URL feed.json GitHub Pages."
                        )
                    )
                }

                // MARK: Feed Status
                Section {
                    LabeledContent {
                        Text("\(store.stories.count)")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(EditorialTheme.ink)
                            .monospacedDigit()
                    } label: {
                        Text(store.t("Stories loaded", "Articles chargés"))
                            .font(.system(size: 14.5))
                            .foregroundStyle(EditorialTheme.secondaryInk)
                    }
                    .listRowBackground(EditorialTheme.elevatedSurface)
                    .listRowSeparatorTint(EditorialTheme.hairline)

                    if !store.generatedAt.isEmpty {
                        LabeledContent {
                            Text(EditorialDateParser.relativeString(from: store.generatedAt))
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(EditorialTheme.secondaryInk)
                        } label: {
                            Text(store.t("Last updated", "Dernière mise à jour"))
                                .font(.system(size: 14.5))
                                .foregroundStyle(EditorialTheme.secondaryInk)
                        }
                        .listRowBackground(EditorialTheme.elevatedSurface)
                        .listRowSeparatorTint(EditorialTheme.hairline)
                    }

                    Button {
                        Task {
                            await store.refresh()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 13, weight: .semibold))
                            Text(store.t("Refresh Now", "Actualiser"))
                                .font(.system(size: 14.5, weight: .semibold))
                        }
                        .foregroundStyle(EditorialTheme.ink)
                    }
                    .listRowBackground(EditorialTheme.elevatedSurface)
                    .listRowSeparatorTint(EditorialTheme.hairline)
                } header: {
                    editorialSectionHeader(store.t("Feed Status", "État du flux"))
                }
            }
            .scrollContentBackground(.hidden)
            .background(EditorialTheme.canvas.ignoresSafeArea())
            .listSectionSpacing(20)
            .animation(reduceMotion ? .none : EditorialMotion.spring, value: store.morningBriefReminderEnabled)
            .navigationTitle(store.t("Settings", "Réglages"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(store.t("Done", "OK")) {
                        dismiss()
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)
                }
            }
            .sheet(isPresented: $showingVisionGuide) {
                VisionGuideSheet()
            }
            .sheet(isPresented: $showingUpdateHistory) {
                UpdateHistorySheet()
                    .environmentObject(store)
            }
        }
    }

    // MARK: - Editorial Section Headers & Footers

    private func editorialSectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(EditorialTheme.metaLabel())
            .tracking(1.1)
            .foregroundStyle(EditorialTheme.secondaryInk)
            .textCase(nil)
            .padding(.bottom, 2)
    }

    private func editorialSectionFooter(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .regular))
            .foregroundStyle(EditorialTheme.tertiaryInk)
            .lineSpacing(2.5)
            .padding(.top, 2)
    }

    // MARK: - Language Control

    private var languageControl: some View {
        HStack(spacing: 4) {
            ForEach(AppLanguage.allCases) { lang in
                let isSelected = store.appLanguage == lang
                Button {
                    performMotion {
                        store.appLanguage = lang
                    }
                } label: {
                    Text(lang.displayName)
                        .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8.5)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                    .fill(EditorialTheme.ink)
                                    .matchedGeometryEffect(id: "settingsLanguagePill", in: languageNamespace)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(EditorialPressButtonStyle())
            }
        }
        .padding(3)
        .background(EditorialTheme.canvas)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.5)
        )
    }

    // MARK: - Morning Brief Length Control

    private var morningBriefLengthRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(store.t("Morning Brief length", "Longueur du Morning Brief"))
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(EditorialTheme.ink)
                Text(store.t("\(store.morningBriefLength) curated stories", "\(store.morningBriefLength) articles sélectionnés"))
                    .font(.system(size: 12))
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                    .monospacedDigit()
            }

            Spacer(minLength: 8)

            HStack(spacing: 0) {
                Button {
                    if store.morningBriefLength > 5 {
                        performSnappy {
                            store.morningBriefLength -= 1
                        }
                    }
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(store.morningBriefLength > 5 ? EditorialTheme.ink : EditorialTheme.tertiaryInk.opacity(0.45))
                        .frame(width: 32, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(EditorialPressButtonStyle())
                .disabled(store.morningBriefLength <= 5)

                Rectangle()
                    .fill(EditorialTheme.hairline)
                    .frame(width: 0.5, height: 16)

                Text("\(store.morningBriefLength)")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)
                    .monospacedDigit()
                    .frame(minWidth: 28)

                Rectangle()
                    .fill(EditorialTheme.hairline)
                    .frame(width: 0.5, height: 16)

                Button {
                    if store.morningBriefLength < 10 {
                        performSnappy {
                            store.morningBriefLength += 1
                        }
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(store.morningBriefLength < 10 ? EditorialTheme.ink : EditorialTheme.tertiaryInk.opacity(0.45))
                        .frame(width: 32, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(EditorialPressButtonStyle())
                .disabled(store.morningBriefLength >= 10)
            }
            .background(EditorialTheme.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
            )
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(store.t("Morning Brief length", "Longueur du Morning Brief"))
        .accessibilityValue(store.t("\(store.morningBriefLength) stories", "\(store.morningBriefLength) articles"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                if store.morningBriefLength < 10 { store.morningBriefLength += 1 }
            case .decrement:
                if store.morningBriefLength > 5 { store.morningBriefLength -= 1 }
            @unknown default:
                break
            }
        }
    }

    // MARK: - Preferred Topics & Keywords

    private var preferredTopicsRow: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 6) {
                Text(store.t("Preferred Topics", "Thèmes préférés"))
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(EditorialTheme.ink)

                Spacer()

                if store.preferredCategories.isEmpty {
                    Text(store.t("All topics", "Tous les thèmes"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                } else {
                    Button(store.t("Reset", "Réinitialiser")) {
                        performMotion {
                            store.preferredCategories.removeAll()
                        }
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .buttonStyle(.plain)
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
                        performMotion {
                            if isSelected {
                                store.preferredCategories.remove(category)
                            } else {
                                store.preferredCategories.insert(category)
                            }
                        }
                    } label: {
                        Text(category.displayName)
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7.5)
                            .background(isSelected ? EditorialTheme.ink : EditorialTheme.canvas)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(EditorialTheme.hairline, lineWidth: isSelected ? 0 : 0.5)
                            )
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                }
            }
        }
        .padding(.vertical, 5)
    }

    private func keywordInputRow(
        title: String,
        placeholder: String,
        text: Binding<String>,
        keywords: [String],
        tint: Color,
        pillIcon: String,
        onAdd: @escaping () -> Void,
        onRemove: @escaping (String) -> Void
    ) -> some View {
        let canAdd = !text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(EditorialTheme.ink)
                Spacer()
                if !keywords.isEmpty {
                    Text("\(keywords.count)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(tint)
                        .monospacedDigit()
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(tint.opacity(0.10))
                        .clipShape(Capsule())
                }
            }

            HStack(spacing: 8) {
                TextField(placeholder, text: text)
                    .font(.system(size: 14))
                    .foregroundStyle(EditorialTheme.ink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { onAdd() }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(EditorialTheme.canvas)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                    )

                Button {
                    onAdd()
                } label: {
                    Text(store.t("Add", "Ajouter"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(canAdd ? EditorialTheme.canvas : EditorialTheme.tertiaryInk)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8.5)
                        .background(canAdd ? EditorialTheme.ink : EditorialTheme.canvas)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(EditorialTheme.hairline, lineWidth: canAdd ? 0 : 0.5)
                        )
                }
                .buttonStyle(EditorialPressButtonStyle())
                .disabled(!canAdd)
            }

            if !keywords.isEmpty {
                keywordPillStrip(
                    keywords: keywords,
                    tint: tint,
                    leadingIcon: pillIcon,
                    onRemove: onRemove
                )
            }
        }
        .padding(.vertical, 5)
    }

    private func keywordPillStrip(
        keywords: [String],
        tint: Color,
        leadingIcon: String,
        onRemove: @escaping (String) -> Void
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(keywords, id: \.self) { keyword in
                    Button {
                        onRemove(keyword)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: leadingIcon)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(tint.opacity(0.75))

                            Text(keyword)
                                .font(.system(size: 12.5, weight: .medium))
                                .lineLimit(1)

                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(tint.opacity(0.65))
                                .padding(.leading, 1)
                        }
                        .foregroundStyle(tint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background(tint.opacity(0.09))
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .stroke(tint.opacity(0.22), lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.92).combined(with: .opacity))
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: - Actions

    private func commitFollowedKeyword() {
        let trimmed = newFollowedKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        performMotion {
            store.addFollowedKeyword(trimmed)
        }
        newFollowedKeyword = ""
    }

    private func commitMutedKeyword() {
        let trimmed = newMutedKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        performMotion {
            store.addMutedKeyword(trimmed)
        }
        newMutedKeyword = ""
    }

    private func performMotion(_ updates: () -> Void) {
        if reduceMotion {
            updates()
        } else {
            withAnimation(EditorialMotion.spring) {
                updates()
            }
        }
    }

    private func performSnappy(_ updates: () -> Void) {
        if reduceMotion {
            updates()
        } else {
            withAnimation(EditorialMotion.snappy) {
                updates()
            }
        }
    }
}

// MARK: - Animated Update History Sheet

private struct HistoryRelease: Identifiable {
    let id: String
    let versionLabel: String
    let kicker: String
    let title: String
    let features: [(icon: String, title: String, detail: String)]
}

private struct UpdateHistorySheet: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var currentPage: Int = 0

    private var releases: [HistoryRelease] {
        [
            HistoryRelease(
                id: "v1.5",
                versionLabel: "V1.5",
                kicker: store.t("SIFT · V1.5 UPDATE", "SIFT · MISE À JOUR V1.5"),
                title: store.t("Hemicycle, Comparator & 6 Thinkers", "Hémicycle, Comparateur & 6 Penseurs"),
                features: [
                    ("building.columns", store.t("Interactive National Assembly Hemicycle", "Hémicycle interactif de l’Assemblée nationale"), store.t("12 parties classified by Conseil d’État order with 144 full untruncated Votons 2027 proposals.", "12 partis classés selon le Conseil d’État avec 144 mesures complètes sourcées sur Votons 2027.")),
                    ("arrow.left.arrow.right", store.t("1v1 Comparator, Bookmarks & Scorecards", "Comparateur 1v1, Favoris & Jauges"), store.t("Compare any two parties by theme, bookmark proposals, and scan Budget / Legal / Timeline pills.", "Comparez deux partis par thème, enregistrez vos mesures et scannez les jauges Budget / Légal / Horizon.")),
                    ("books.vertical.fill", store.t("6 Economic & Policy Thinkers", "6 Penseurs & Recherche économique"), store.t("Horizontal carousel featuring Hickel, Piketty, Zucman, Tirole, Duflo, and Aghion.", "Carrousel de dossiers : Hickel, Piketty, Zucman, Tirole, Duflo et Aghion.")),
                    ("info.circle", store.t("Recalibrated Media Grid & Case-by-Case (i)", "Grille médias & Popup (i) au cas par cas"), store.t("Updated French media placements with an (i) button on every story and Morning Brief card.", "Positionnements médias FR affinés et bouton (i) sur chaque article et Morning Brief."))
                ]
            ),
            HistoryRelease(
                id: "v1.4",
                versionLabel: "V1.4",
                kicker: store.t("SIFT · V1.4 UPDATE", "SIFT · MISE À JOUR V1.4"),
                title: store.t("Morning Brief Swipe & Fact-Checking", "Swipe Morning Brief & Fact-Checking"),
                features: [
                    ("hand.tap", store.t("Instagram-Style Morning Brief", "Morning Brief style Stories"), store.t("120Hz horizontal swipe and edge-tap navigation between curated Morning Brief stories.", "Navigation fluide par swipe horizontal et tap sur les bords dans le Morning Brief.")),
                    ("checklist", store.t("3-Block Fact-Checking", "Fact-checking en 3 blocs"), store.t("Separate Empirical Data, Supporting Studies, and Counter-Evidence across CEPII, OFCE & ADEME.", "Données empiriques, études pour et arguments contre séparés clairement.")),
                    ("globe", store.t("Instant EN / FR Switch", "Bascule EN / FR instantanée"), store.t("Full bilingual support across feed, settings, and political research.", "Support bilingue complet dans le flux, les réglages et les dossiers."))
                ]
            ),
            HistoryRelease(
                id: "v1.2",
                versionLabel: "V1.2",
                kicker: store.t("SIFT · V1.2 UPDATE", "SIFT · MISE À JOUR V1.2"),
                title: store.t("Personalization & Clean Reader", "Personnalisation & Lecture épurée"),
                features: [
                    ("slider.horizontal.3", store.t("For You Feed & Brief Length", "Flux « Pour vous » & Durée du Brief"), store.t("Follow or mute keywords, pick favorite topics, and customize your 5–10 story Morning Brief.", "Suivez ou masquez des mots-clés, choisissez vos thèmes et réglez la longueur du Morning Brief.")),
                    ("doc.text.magnifyingglass", store.t("Full-Text Clean Reader", "Lecteur complet épuré"), store.t("Expandable verbatim summaries with already-read tracking across the app.", "Résumés complets extensibles avec suivi des articles déjà lus.")),
                    ("square.stack.3d.up", store.t("Sharper Multi-Source Clustering", "Regroupement multi-sources affiné"), store.t("Tighter headline and entity matching across 80+ international and French outlets.", "Regroupement plus précis des sujets entre plus de 80 médias."))
                ]
            )
        ]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    ForEach(Array(releases.enumerated()), id: \.element.id) { idx, rel in
                        let isSelected = currentPage == idx
                        Button {
                            if reduceMotion {
                                currentPage = idx
                            } else {
                                withAnimation(EditorialMotion.spring) {
                                    currentPage = idx
                                }
                            }
                        } label: {
                            Text(rel.versionLabel)
                                .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6.5)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? EditorialTheme.ink : EditorialTheme.elevatedSurface)
                                )
                                .overlay(
                                    Capsule()
                                        .stroke(EditorialTheme.hairline, lineWidth: isSelected ? 0 : 0.6)
                                )
                        }
                        .buttonStyle(EditorialPressButtonStyle())
                    }
                }
                .padding(.top, 10)
                .padding(.bottom, 6)

                TabView(selection: $currentPage) {
                    ForEach(Array(releases.enumerated()), id: \.element.id) { idx, release in
                        HistoryReleaseSlide(
                            release: release,
                            isActive: currentPage == idx,
                            reduceMotion: reduceMotion
                        )
                        .tag(idx)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(reduceMotion ? .none : EditorialMotion.spring, value: currentPage)

                VStack(spacing: 14) {
                    HStack(spacing: 7) {
                        ForEach(0..<releases.count, id: \.self) { idx in
                            Capsule()
                                .fill(idx == currentPage ? EditorialTheme.ink : EditorialTheme.hairline)
                                .frame(width: idx == currentPage ? 22 : 6, height: 6)
                                .animation(reduceMotion ? .none : EditorialMotion.spring, value: currentPage)
                        }
                    }

                    Button {
                        if currentPage < releases.count - 1 {
                            if reduceMotion {
                                currentPage += 1
                            } else {
                                withAnimation(EditorialMotion.spring) {
                                    currentPage += 1
                                }
                            }
                        } else {
                            dismiss()
                        }
                    } label: {
                        Text(currentPage < releases.count - 1 ? store.t("Next Version", "Version précédente") : store.t("Done", "Fermer"))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(EditorialTheme.canvas)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(EditorialTheme.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 16)
                .background(EditorialTheme.canvas)
            }
            .background(EditorialTheme.canvas.ignoresSafeArea())
            .navigationTitle(store.t("Update History", "Historique des mises à jour"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(store.t("Done", "OK")) {
                        dismiss()
                    }
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)
                }
            }
        }
    }
}

private struct HistoryReleaseSlide: View {
    let release: HistoryRelease
    let isActive: Bool
    let reduceMotion: Bool
    @State private var revealed = false

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(release.kicker)
                        .font(EditorialTheme.metaLabel())
                        .tracking(1.4)
                        .foregroundStyle(EditorialTheme.secondaryInk)

                    Text(release.title)
                        .font(.system(size: 25, weight: .bold, design: .serif))
                        .foregroundStyle(EditorialTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .opacity(revealed ? 1 : 0)
                .offset(y: revealed ? 0 : 12)
                .animation(reduceMotion ? .none : EditorialMotion.spring, value: revealed)

                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(release.features.enumerated()), id: \.offset) { idx, item in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: item.icon)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(EditorialTheme.ink)
                                .frame(width: 30, height: 30)
                                .background(EditorialTheme.canvas)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                                )

                            VStack(alignment: .leading, spacing: 3.5) {
                                Text(item.title)
                                    .font(.system(size: 15.5, weight: .semibold, design: .serif))
                                    .foregroundStyle(EditorialTheme.ink)
                                    .fixedSize(horizontal: false, vertical: true)

                                Text(item.detail)
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                                    .lineSpacing(3)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(14)
                        .background(EditorialTheme.elevatedSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                        )
                        .opacity(revealed ? 1 : 0)
                        .offset(y: revealed ? 0 : 18)
                        .scaleEffect(revealed ? 1 : 0.97)
                        .animation(
                            reduceMotion ? .none : EditorialMotion.spring.delay(Double(idx) * 0.07 + 0.06),
                            value: revealed
                        )
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
        .onAppear {
            if isActive { revealed = true }
        }
        .onChange(of: isActive) { _, active in
            if active {
                revealed = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
                    revealed = true
                }
            }
        }
    }
}
