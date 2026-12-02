import SwiftUI

struct SettingsSheet: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var languageNamespace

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
