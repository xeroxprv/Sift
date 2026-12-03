import SwiftUI

struct SavedView: View {
    @EnvironmentObject private var store: NewsStore

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(store.t("Saved", "Enregistrés"))
                            .font(EditorialTheme.mastheadTitle())
                            .foregroundStyle(EditorialTheme.ink)
                            .padding(.horizontal, 20)
                            .padding(.top, 16)
                            .padding(.bottom, 14)

                        readingBalanceCard
                            .padding(.horizontal, 20)
                            .padding(.bottom, 18)

                        Divider()
                            .overlay(EditorialTheme.hairline)

                        if store.savedStories.isEmpty {
                            VStack(spacing: 8) {
                                Text(store.t("No saved stories", "Aucun article enregistré"))
                                    .font(EditorialTheme.cardHeadline())
                                    .foregroundStyle(EditorialTheme.ink)
                                Text(store.t("Bookmark articles from Today or Search to read them later.", "Enregistrez des articles depuis Aujourd’hui ou Recherche pour les lire plus tard."))
                                    .font(EditorialTheme.summaryCopy())
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 32)
                            .padding(.vertical, 64)
                        } else {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(store.savedStories.enumerated()), id: \.element.id) { index, story in
                                    NavigationLink(value: story) {
                                        StoryRow(
                                            story: story,
                                            showBias: store.showBiasInFeed
                                        )
                                        .padding(.horizontal, 20)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            store.toggleSave(story)
                                        } label: {
                                            Label("Remove Bookmark", systemImage: "bookmark.slash")
                                        }
                                    }

                                    if index < store.savedStories.count - 1 {
                                        Divider()
                                            .overlay(EditorialTheme.hairline)
                                            .padding(.horizontal, 20)
                                    }
                                }
                            }
                        }
                    }
                    .frame(width: proxy.size.width, alignment: .leading)
                    .padding(.bottom, 24)
                }
            }
            .background(EditorialTheme.canvas.ignoresSafeArea())
            .navigationBarHidden(true)
            .navigationDestination(for: StoryItem.self) { story in
                StoryDetailView(story: story)
            }
        }
    }

    private var readingBalanceCard: some View {
        let balance = store.readingBalance
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(store.t("YOUR READING BALANCE", "VOTRE ÉQUILIBRE DE LECTURE"))
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.1)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Spacer()

                if balance.totalReads > 0 {
                    Button(store.t("Reset", "Réinitialiser")) {
                        store.resetReadingBalance()
                    }
                    .font(EditorialTheme.caption())
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                }
            }

            if balance.totalReads == 0 {
                Text("Articles you open will quietly build your personal media spectrum here.")
                    .font(EditorialTheme.caption())
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            } else {
                CoverageSpectrumBar(
                    leftShare: balance.leftShare,
                    centerShare: balance.centerShare,
                    rightShare: balance.rightShare,
                    height: 4
                )

                Text("\(balance.totalReads) \(balance.totalReads == 1 ? "article" : "articles") read")
                    .font(.system(size: 11))
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            }
        }
        .padding(14)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.5)
        )
    }
}
