import SwiftUI

struct SettingsSheet: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.dismiss) private var dismiss
    @State private var showingVisionGuide = false

    var body: some View {
        NavigationStack {
            Form {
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
}
