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
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Preferred Topics")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(EditorialTheme.ink)
                            Spacer()
                            if store.preferredCategories.isEmpty {
                                Text("All topics")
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
                        Text("Followed Keywords")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(EditorialTheme.ink)

                        HStack(spacing: 8) {
                            TextField("e.g. AI, ECB, climate…", text: $newFollowedKeyword)
                                .font(.system(size: 14))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .submitLabel(.done)
                                .onSubmit { commitFollowedKeyword() }

                            Button("Add") {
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
                        Text("Muted Keywords")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(EditorialTheme.ink)

                        HStack(spacing: 8) {
                            TextField("Hide stories mentioning…", text: $newMutedKeyword)
                                .font(.system(size: 14))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .submitLabel(.done)
                                .onSubmit { commitMutedKeyword() }

                            Button("Add") {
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
                            Text("Morning Brief length")
                            Spacer()
                            Text("\(store.morningBriefLength) stories")
                                .foregroundStyle(EditorialTheme.secondaryInk)
                                .monospacedDigit()
                        }
                    }

                    Toggle("Daily Morning Brief reminder", isOn: $store.morningBriefReminderEnabled)

                    if store.morningBriefReminderEnabled {
                        DatePicker(
                            "Reminder time",
                            selection: reminderTimeBinding,
                            displayedComponents: .hourAndMinute
                        )
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                    }
                } header: {
                    Text("Feed & Morning Brief")
                } footer: {
                    Text("Preferred topics and followed keywords boost matching stories in your feed and Morning Brief. Muted keywords hide matching stories.")
                }

                Section("Reading Experience") {
                    Toggle("Subtle bias indicator in feed", isOn: $store.showBiasInFeed)
                    Toggle("Open articles in Reader Mode", isOn: $store.openInReaderMode)
                    Toggle("Include French sources", isOn: $store.includeFrenchNews)
                    Button("Left, Center & Right Guide") {
                        showingVisionGuide = true
                    }
                    Button("Replay Welcome Tour") {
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
                        Button("Use On-Device Live RSS") {
                            store.cloudFeedURL = ""
                        }
                    }
                } header: {
                    Text("Optional Cloud Pipeline")
                } footer: {
                    Text("Leave blank to fetch and cluster live RSS directly on your iPhone. Paste your GitHub Pages feed.json URL to use cloud clustering & Gemini summaries.")
                }

                Section("Feed Status") {
                    LabeledContent("Stories loaded", value: "\(store.stories.count)")
                    if !store.generatedAt.isEmpty {
                        LabeledContent("Last updated", value: EditorialDateParser.relativeString(from: store.generatedAt))
                    }
                    Button("Refresh Now") {
                        Task {
                            await store.refresh()
                        }
                    }
                }
            }
            .animation(reduceMotion ? .none : EditorialMotion.spring, value: store.morningBriefReminderEnabled)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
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
