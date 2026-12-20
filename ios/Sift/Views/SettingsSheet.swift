import SwiftUI

struct SettingsSheet: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var languageNamespace

    private enum ActiveSettingsSheet: Identifiable {
        case visionGuide
        case feedback

        var id: Int {
            switch self {
            case .visionGuide: return 0
            case .feedback: return 1
            }
        }
    }

    @State private var activeSheet: ActiveSettingsSheet?
    @State private var showingUpdateHistory = false
    @State private var pendingReplayTour = false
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
                        .listRowSeparatorTint(EditorialTheme.hairline)

                    Toggle(isOn: $store.translateEnglishToFrench) {
                        Text(store.t("Translate English articles to French", "Traduire les articles en anglais"))
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundStyle(EditorialTheme.ink)
                    }
                    .tint(EditorialTheme.ink)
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
                        activeSheet = .visionGuide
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
                        .contentShape(Rectangle())
                    }
                    .listRowBackground(EditorialTheme.elevatedSurface)
                    .listRowSeparatorTint(EditorialTheme.hairline)

                    Button {
                        pendingReplayTour = true
                        dismiss()
                    } label: {
                        HStack {
                            Label(
                                store.t("Replay Welcome Tour", "Revoir la présentation"),
                                systemImage: "newspaper"
                            )
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundStyle(EditorialTheme.ink)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                        }
                        .contentShape(Rectangle())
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
                        .contentShape(Rectangle())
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

                // MARK: Feedback & Support
                Section {
                    Button {
                        activeSheet = .feedback
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "bubble.left.and.exclamationmark.bubble.right")
                                .font(.system(size: 14, weight: .semibold))
                            Text(store.t("Send Feedback / Report an Issue", "Donner mon avis / Signaler un bug"))
                                .font(.system(size: 14.5, weight: .semibold))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                        }
                        .foregroundStyle(EditorialTheme.ink)
                        .contentShape(Rectangle())
                    }
                    .listRowBackground(EditorialTheme.elevatedSurface)
                    .listRowSeparatorTint(EditorialTheme.hairline)
                } header: {
                    editorialSectionHeader(store.t("Feedback & Support", "Avis & Support"))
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
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .visionGuide:
                    VisionGuideSheet()
                case .feedback:
                    FeedbackSheet()
                        .environmentObject(store)
                }
            }
            .fullScreenCover(isPresented: $showingUpdateHistory) {
                UpdateHistorySheet()
                    .environmentObject(store)
            }
            .onDisappear {
                if pendingReplayTour {
                    pendingReplayTour = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        NotificationCenter.default.post(name: .siftReplayOnboardingTour, object: nil)
                    }
                }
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

// MARK: - Animated Update History Sheet (Welcome Tour Layout)

private struct HistoryRelease: Identifiable {
    let id: String
    let icon: String
    let versionLabel: String
    let kicker: String
    let title: String
    let subtitle: String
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
                icon: "building.columns",
                versionLabel: "V1.5",
                kicker: store.t("V1.5 · LATEST UPDATE", "V1.5 · DERNIÈRE MISE À JOUR"),
                title: store.t("Votons 2027 & Academic Analysis", "Votons 2027 & Analyse Académique"),
                subtitle: store.t(
                    "15 parties, 509 full measures across 8 exact categories, with pre-computed academic & normative analysis.",
                    "15 partis, 509 mesures complètes classées en 8 catégories avec analyse académique, empirique et normative."
                ),
                features: [
                    ("books.vertical.fill", store.t("509 Measures · 15 Parties", "509 mesures · 15 partis"), store.t("Including Lisnard, Villepin & Dupont-Aignan, grouped by Votons 2027 categories.", "Avec Lisnard, Villepin et Dupont-Aignan, classées selon les 8 catégories de Votons 2027.")),
                    ("text.quote", store.t("Academic & Normative Review", "Analyse Académique & Normative"), store.t("Economists, sociologists, empirical studies, and normative effects/morality assessment.", "Auteurs/penseurs (éco, socio, philo), études empiriques et évaluation des effets et de la moralité.")),
                    ("arrow.left.arrow.right", store.t("Hemicycle & 1v1 Comparator", "Hémicycle & Comparateur 1v1"), store.t("Interactive National Assembly seating, 1v1 party comparison, bookmarks, and scorecards.", "Hémicycle interactif, comparateur 1v1, favoris et jauges Budget / Légal / Horizon."))
                ]
            ),
            HistoryRelease(
                id: "v1.4",
                icon: "hand.tap",
                versionLabel: "V1.4",
                kicker: store.t("V1.4 · UPDATE", "V1.4 · MISE À JOUR"),
                title: store.t("Morning Brief Swipe & Media Grid", "Morning Brief & Grille Médias"),
                subtitle: store.t(
                    "120Hz story-style Morning Brief navigation and transparent case-by-case media placement.",
                    "Navigation fluide style Stories dans le Morning Brief et transparence du positionnement média."
                ),
                features: [
                    ("hand.draw", store.t("120Hz Swipe & Edge Tap", "Swipe 120Hz & Tap sur les bords"), store.t("Move effortlessly between Morning Brief stories with horizontal swipe or 22% edge tap.", "Passez d’une actualité à l’autre d’un geste fluide ou d’un tap sur le bord.")),
                    ("info.circle", store.t("Case-by-Case (i) Guide", "Popup (i) au cas par cas"), store.t("Tap (i) on any story or brief card to see why it is placed where it is, ownership, and method.", "Touchez (i) sur chaque article pour voir la raison du classement, l’actionnariat et la méthode.")),
                    ("slider.horizontal.below.rectangle", store.t("Recalibrated Media Grid", "Grille médias recalibrée"), store.t("Updated French outlet placements across the 5-point editorial spectrum.", "Positionnements médias FR affinés sur la grille éditoriale en 5 crans."))
                ]
            ),
            HistoryRelease(
                id: "v1.3",
                icon: "books.vertical",
                versionLabel: "V1.3",
                kicker: store.t("V1.3 · UPDATE", "V1.3 · MISE À JOUR"),
                title: store.t("3-Block Fact-Checking & Thinkers", "Fact-Checking & Penseurs Économiques"),
                subtitle: store.t(
                    "Economic & policy research dossiers alongside empirical counter-evidence.",
                    "Dossiers de recherche économique et séparation claire des preuves empiriques."
                ),
                features: [
                    ("person.3", store.t("6 Economic Thinkers Carousel", "Carrousel de 6 Penseurs"), store.t("Hickel, Piketty, Zucman, Tirole, Duflo, and Aghion with core ideas and studies.", "Hickel, Piketty, Zucman, Tirole, Duflo et Aghion avec leurs idées phares et études.")),
                    ("checklist", store.t("3-Block Evidence Breakdown", "Preuves en 3 blocs"), store.t("Separate Empirical Data, Supporting Studies, and Counter-Evidence (OFCE, CEPII, ADEME).", "Données empiriques, arguments pour et limites séparés clairement.")),
                    ("globe", store.t("Instant EN / FR Switch", "Bascule EN / FR instantanée"), store.t("Switch language anytime in Settings across feed and research.", "Changez de langue à tout moment dans les Réglages."))
                ]
            ),
            HistoryRelease(
                id: "v1.2",
                icon: "newspaper",
                versionLabel: "V1.2",
                kicker: store.t("V1.2 · UPDATE", "V1.2 · MISE À JOUR"),
                title: store.t("Personalization & Clean Reader", "Personnalisation & Lecture Épurée"),
                subtitle: store.t(
                    "Tailor your feed, customize your Morning Brief length, and read distraction-free.",
                    "Personnalisez votre flux, la durée du Morning Brief et profitez d’une lecture sans bruit."
                ),
                features: [
                    ("slider.horizontal.3", store.t("For You & Keywords", "Flux « Pour vous » & Mots-clés"), store.t("Follow or mute keywords, pick favorite topics, and set Morning Brief to 5–10 stories.", "Suivez ou masquez des mots-clés et réglez votre Morning Brief de 5 à 10 actualités.")),
                    ("doc.text.magnifyingglass", store.t("Full-Text Clean Reader", "Lecteur complet épuré"), store.t("Expandable verbatim summaries with subtle READ tracking across the app.", "Résumés complets extensibles avec suivi des articles déjà lus.")),
                    ("square.stack.3d.up", store.t("Sharper Clustering", "Regroupement multi-sources"), store.t("Tighter story grouping across 80+ international and French outlets.", "Regroupement plus précis des sujets entre plus de 80 médias."))
                ]
            ),
            HistoryRelease(
                id: "v1.1",
                icon: "newspaper",
                versionLabel: "V1.1",
                kicker: store.t("V1.1 · LAUNCH", "V1.1 · LANCEMENT"),
                title: store.t("Sift Editorial & Academic Lens", "Spectre Éditorial & Recherche"),
                subtitle: store.t(
                    "The foundation of Sift: neutral multi-source news, political spectrum, and live academic papers.",
                    "Les fondations de Sift : actualités multi-sources, spectre politique et études scientifiques."
                ),
                features: [
                    ("scale.3d", store.t("Left · Center · Right Spectrum", "Spectre Gauche · Centre · Droite"), store.t("Compare how different outlets frame the same story with ownership & factuality context.", "Comparez le cadrage des médias avec actionnariat et fiabilité.")),
                    ("graduationcap", store.t("OpenAlex & Crossref Papers", "Études OpenAlex & Crossref"), store.t("Peer-reviewed academic research matched directly to news stories.", "Articles de recherche évalués par les pairs associés aux actualités.")),
                    ("bookmark", store.t("Reading Balance & Bookmarks", "Équilibre de lecture & Favoris"), store.t("Track your personal media balance quietly in Saved.", "Suivez votre équilibre de lecture dans Enregistrés."))
                ]
            )
        ]
    }

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                topBar

                TabView(selection: $currentPage) {
                    ForEach(Array(releases.enumerated()), id: \.element.id) { idx, release in
                        HistoryReleaseSlide(
                            release: release,
                            isActive: currentPage == idx,
                            availableWidth: proxy.size.width,
                            reduceMotion: reduceMotion
                        )
                        .tag(idx)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(reduceMotion ? .none : EditorialMotion.spring, value: currentPage)

                bottomControls
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .background(EditorialTheme.canvas.ignoresSafeArea())
        }
    }

    private var topBar: some View {
        HStack {
            Text(store.t("SIFT · UPDATES", "SIFT · MISES À JOUR"))
                .font(.system(size: 13, weight: .bold, design: .serif))
                .tracking(2.0)
                .foregroundStyle(EditorialTheme.ink)

            Spacer()

            Button(store.t("Close", "Fermer")) {
                dismiss()
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(EditorialTheme.secondaryInk)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    private var bottomControls: some View {
        VStack(spacing: 18) {
            HStack(spacing: 7) {
                ForEach(Array(releases.enumerated()), id: \.element.id) { idx, rel in
                    Capsule()
                        .fill(idx == currentPage ? EditorialTheme.ink : EditorialTheme.hairline)
                        .frame(width: idx == currentPage ? 22 : 6, height: 6)
                        .animation(reduceMotion ? .none : EditorialMotion.spring, value: currentPage)
                        .onTapGesture {
                            if reduceMotion {
                                currentPage = idx
                            } else {
                                withAnimation(EditorialMotion.spring) {
                                    currentPage = idx
                                }
                            }
                        }
                        .accessibilityLabel(rel.versionLabel)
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
                HStack(spacing: 8) {
                    Text(currentPage == releases.count - 1 ? store.t("Done", "Terminer") : store.t("Next", "Suivant"))
                        .font(.system(size: 15.5, weight: .semibold))
                        .contentTransition(.opacity)
                    Image(systemName: currentPage == releases.count - 1 ? "checkmark" : "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(EditorialTheme.canvas)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(EditorialTheme.ink)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(EditorialPressButtonStyle())
            .padding(.horizontal, 24)
        }
        .padding(.top, 10)
        .padding(.bottom, 22)
        .background(EditorialTheme.canvas)
    }
}

private struct HistoryReleaseSlide: View {
    let release: HistoryRelease
    let isActive: Bool
    let availableWidth: CGFloat
    let reduceMotion: Bool

    @State private var beatBadge = false
    @State private var beatCopy = false
    @State private var beatPreview = false

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(EditorialTheme.elevatedSurface)
                        .frame(width: 56, height: 56)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(EditorialTheme.hairline, lineWidth: 0.7)
                        )
                    Image(systemName: release.icon)
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(EditorialTheme.ink)
                }
                .scaleEffect(beatBadge ? 1 : 0.76)
                .opacity(beatBadge ? 1 : 0)
                .padding(.top, 16)
                .padding(.bottom, 18)

                Text(release.kicker)
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.4)
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .opacity(beatCopy ? 1 : 0)
                    .offset(y: beatCopy ? 0 : 10)
                    .padding(.bottom, 6)

                Text(release.title)
                    .font(.system(size: 26, weight: .bold, design: .serif))
                    .foregroundStyle(EditorialTheme.ink)
                    .multilineTextAlignment(.center)
                    .opacity(beatCopy ? 1 : 0)
                    .offset(y: beatCopy ? 0 : 14)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 10)

                Text(release.subtitle)
                    .font(.system(size: 14.5))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3.5)
                    .opacity(beatCopy ? 1 : 0)
                    .offset(y: beatCopy ? 0 : 12)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 22)

                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(release.features.enumerated()), id: \.offset) { idx, item in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: item.icon)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(EditorialTheme.ink)
                                .frame(width: 28, height: 28)
                                .background(EditorialTheme.canvas)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                                )

                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title)
                                    .font(.system(size: 15, weight: .semibold, design: .serif))
                                    .foregroundStyle(EditorialTheme.ink)
                                    .fixedSize(horizontal: false, vertical: true)

                                Text(item.detail)
                                    .font(.system(size: 13))
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                                    .lineSpacing(2.5)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if idx < release.features.count - 1 {
                            Divider()
                                .overlay(EditorialTheme.hairline)
                        }
                    }
                }
                .padding(16)
                .frame(width: max(260, availableWidth - 48), alignment: .leading)
                .background(EditorialTheme.elevatedSurface)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                )
                .opacity(beatPreview ? 1 : 0)
                .offset(y: beatPreview ? 0 : 20)
                .scaleEffect(beatPreview ? 1 : 0.96)
                .padding(.bottom, 20)
            }
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            if isActive { triggerEntrance() }
        }
        .onChange(of: isActive) { _, active in
            if active {
                triggerEntrance()
            } else {
                beatBadge = false
                beatCopy = false
                beatPreview = false
            }
        }
    }

    private func triggerEntrance() {
        if reduceMotion {
            beatBadge = true
            beatCopy = true
            beatPreview = true
            return
        }
        beatBadge = false
        beatCopy = false
        beatPreview = false
        withAnimation(EditorialMotion.spring.delay(0.04)) {
            beatBadge = true
        }
        withAnimation(EditorialMotion.spring.delay(0.11)) {
            beatCopy = true
        }
        withAnimation(EditorialMotion.spring.delay(0.19)) {
            beatPreview = true
        }
    }
}
