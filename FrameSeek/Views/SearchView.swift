import SwiftUI
import Photos

private struct DetailTarget: Identifiable {
    let id: String
    let asset: PHAsset
}

struct SearchView: View {
    @EnvironmentObject private var appModel: AppModel
    @State private var query = ""
    @State private var results: [SearchResult] = []
    @State private var hasSearched = false
    @State private var isSearching = false
    @State private var detailTarget: DetailTarget?

    private let columns = [GridItem(.adaptive(minimum: 110), spacing: 4)]

    var body: some View {
        NavigationStack {
            ScrollView {
                if !hasSearched {
                    emptyPrompt
                } else if results.isEmpty && !isSearching {
                    ContentUnavailableView.search(text: query)
                        .padding(.top, 60)
                } else {
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(results) { result in
                            PhotoThumbnailView(localIdentifier: result.id)
                                .aspectRatio(1, contentMode: .fill)
                                .clipped()
                                .contentShape(Rectangle())
                                .onTapGesture { openDetail(for: result) }
                        }
                    }
                }
            }
            .navigationTitle("FrameSeek")
            .searchable(text: $query, prompt: "Describe a photo…")
            .onSubmit(of: .search) { runSearch() }
            .onChange(of: query) { _, newValue in
                if newValue.isEmpty {
                    results = []
                    hasSearched = false
                }
            }
            .overlay {
                if isSearching {
                    ProgressView()
                }
            }
            .fullScreenCover(item: $detailTarget) { target in
                PhotoDetailView(asset: target.asset)
            }
        }
    }

    private var emptyPrompt: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkle.magnifyingglass")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("Describe a photo to find it")
                .font(.headline)
            Text("Try “dog at the beach” or “birthday cake”")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 80)
    }

    private func openDetail(for result: SearchResult) {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [result.id], options: nil).firstObject else {
            return
        }
        detailTarget = DetailTarget(id: result.id, asset: asset)
    }

    private func runSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = []
            hasSearched = false
            return
        }

        isSearching = true
        hasSearched = true

        // Force-unwrap is safe here: SearchView only ever appears once AppModel's
        // loadState is .ready, which guarantees these are non-nil.
        let textEncoder = appModel.textEncoder!
        let embeddingStore = appModel.embeddingStore!

        Task {
            let matches: [SearchResult] = await Task.detached(priority: .userInitiated) {
                guard let queryVector = try? textEncoder.embed(query: trimmed) else { return [] }
                guard let candidates = try? embeddingStore.allEmbeddings() else { return [] }
                let ranked = SimilaritySearch.topMatches(query: queryVector, candidates: candidates, limit: 60)
                return ranked.map { SearchResult(id: $0.localIdentifier, score: $0.score) }
            }.value

            results = matches
            isSearching = false
        }
    }
}
