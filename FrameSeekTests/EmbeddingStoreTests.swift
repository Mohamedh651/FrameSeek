import Foundation
import Testing
@testable import FrameSeek

struct EmbeddingStoreTests {
    private let path = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).sqlite")

    @Test func savesAndReadsBackAVector() throws {
        let store = try EmbeddingStore(path: path)
        try store.save(localIdentifier: "photo-1", vector: [0.25, -1.5, 3])
        let all = try store.allEmbeddings()
        #expect(all.count == 1)
        #expect(all.first?.id == "photo-1")
        #expect(all.first?.vector == [0.25, -1.5, 3])
    }

    @Test func savingTheSamePhotoTwiceReplacesIt() throws {
        let store = try EmbeddingStore(path: path)
        try store.save(localIdentifier: "photo-1", vector: [1])
        try store.save(localIdentifier: "photo-1", vector: [2])
        #expect(store.count == 1)
        #expect(try store.allEmbeddings().first?.vector == [2])
    }

    @Test func deletesOnlyTheGivenPhotos() throws {
        let store = try EmbeddingStore(path: path)
        for id in ["a", "b", "c"] { try store.save(localIdentifier: id, vector: [1]) }
        try store.delete(localIdentifiers: ["a", "c"])
        #expect(try store.indexedIdentifiers() == ["b"])
    }

    @Test func keepsEmbeddingsAfterReopening() throws {
        do {
            let store = try EmbeddingStore(path: path)
            try store.save(localIdentifier: "photo-1", vector: [1, 2])
        }
        #expect(try EmbeddingStore(path: path).indexedIdentifiers() == ["photo-1"])
    }
}
