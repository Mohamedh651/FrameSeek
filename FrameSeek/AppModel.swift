import Foundation
import Combine
import Photos

@MainActor
final class AppModel: ObservableObject {
    enum LoadState {
        case loading
        case ready
        case failed(String)
    }

    @Published private(set) var loadState: LoadState = .loading
    @Published var authorizationStatus: PHAuthorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)

    var isReady: Bool {
        if case .ready = loadState { return true }
        return false
    }

    private(set) var embeddingStore: EmbeddingStore!
    private(set) var imageEncoder: CLIPImageEncoder!
    private(set) var textEncoder: CLIPTextEncoder!
    private(set) var indexer: PhotoIndexer!

    /// Loading the CLIP models is slow (hundreds of MB, especially on the Simulator's
    /// CPU-only fallback), so it happens off the main thread with a loading screen
    /// shown in the meantime — the app used to do this synchronously in init(),
    /// which blocked the very first frame from appearing at all.
    func loadIfNeeded() async {
        guard case .loading = loadState else { return }

        do {
            let supportDir = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            ).appendingPathComponent("FrameSeek", isDirectory: true)
            try FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
            let dbPath = supportDir.appendingPathComponent("embeddings.sqlite")

            let (store, imgEncoder, txtEncoder) = try await Task.detached(priority: .userInitiated) {
                let store = try EmbeddingStore(path: dbPath)
                let imgEncoder = try CLIPImageEncoder()
                let txtEncoder = try CLIPTextEncoder()
                return (store, imgEncoder, txtEncoder)
            }.value

            embeddingStore = store
            imageEncoder = imgEncoder
            textEncoder = txtEncoder
            indexer = PhotoIndexer(embeddingStore: store, imageEncoder: imgEncoder)
            loadState = .ready
        } catch {
            loadState = .failed("\(error)")
        }
    }

    func requestAccess() async {
        authorizationStatus = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }
}
