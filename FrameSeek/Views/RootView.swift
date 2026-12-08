import SwiftUI
import Photos

struct RootView: View {
    @EnvironmentObject private var appModel: AppModel

    var body: some View {
        Group {
            switch appModel.loadState {
            case .loading:
                LaunchLoadingView()
            case .failed(let message):
                LaunchErrorView(message: message)
            case .ready:
                readyContent
            }
        }
        .task {
            await appModel.loadIfNeeded()
        }
        // Re-runs whenever authorization changes (e.g. right after the user grants
        // access), and also once on launch if access was already granted previously.
        // indexLibraryIfNeeded() only processes photos it hasn't embedded yet, so
        // calling it here every time is cheap.
        // Keyed on readiness too: if access was granted on an earlier launch, this first runs
        // while the models are still loading, and must run again once they're ready.
        .task(id: IndexTrigger(status: appModel.authorizationStatus, ready: appModel.isReady)) {
            guard case .ready = appModel.loadState else { return }
            guard appModel.authorizationStatus == .authorized || appModel.authorizationStatus == .limited else {
                return
            }
            await appModel.indexer.indexLibraryIfNeeded()
        }
    }

    @ViewBuilder
    private var readyContent: some View {
        switch appModel.authorizationStatus {
        case .authorized, .limited:
            // The tabs stay alive under the indexing screen, so new photos arriving
            // (which re-runs indexing) don't wipe an open chat or search.
            TabView {
                Tab("Search", systemImage: "magnifyingglass") { SearchView() }
                Tab("Ask", systemImage: "bubble.left.and.text.bubble.right") { ChatView() }
            }
            .overlay {
                if appModel.indexer.isIndexing {
                    IndexingView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(.systemBackground))
                }
            }
        default:
            PermissionView()
        }
    }
}

private struct IndexTrigger: Equatable {
    let status: PHAuthorizationStatus
    let ready: Bool
}

private struct LaunchLoadingView: View {
    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text("Loading FrameSeek…")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

private struct LaunchErrorView: View {
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40))
                .foregroundStyle(.orange)
            Text("FrameSeek couldn't start")
                .font(.headline)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
    }
}
