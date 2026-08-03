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
        .task(id: appModel.authorizationStatus) {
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
            if appModel.indexer.isIndexing {
                IndexingView()
            } else {
                SearchView()
            }
        default:
            PermissionView()
        }
    }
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
