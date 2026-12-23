import Foundation
import Testing
@testable import FrameSeek

struct BPETokenizerTests {
    /// The real CLIP vocabulary and merges that ship in the app bundle.
    private func clipTokenizer() throws -> BPETokenizer {
        let merges = try #require(Bundle.main.url(forResource: "merges", withExtension: "txt"))
        let vocab = try #require(Bundle.main.url(forResource: "vocab", withExtension: "json"))
        return try BPETokenizer(mergesAt: merges, vocabularyAt: vocab)
    }

    @Test func matchesOpenAICLIPTokenIDs() throws {
        let (_, ids) = try clipTokenizer().tokenize(input: "a photo of a cat")
        #expect(ids == [49406, 320, 1125, 539, 320, 2368, 49407])
    }

    @Test func ignoresCaseAndExtraWhitespace() throws {
        let tokenizer = try clipTokenizer()
        let plain = tokenizer.tokenize(input: "a photo of a cat").tokenIDs
        #expect(tokenizer.tokenize(input: "  A  Photo\n of a CAT ").tokenIDs == plain)
    }

    @Test func padsToTheRequestedLength() throws {
        let (tokens, ids) = try clipTokenizer().tokenize(input: "cat", minCount: 77)
        #expect(tokens.count == 77)
        #expect(ids.prefix(3) == [49406, 2368, 49407])
        #expect(ids.dropFirst(3).allSatisfy { $0 == 0 })
    }

    @Test func appliesTheLowestRankedMergeFirst() {
        let merges: [BPETokenizer.TokenPair: Int] = [.init("b", "c</w>"): 0, .init("a", "b"): 1]
        let tokenizer = BPETokenizer(merges: merges, vocabulary: [:])
        #expect(tokenizer.encode(input: "abc") == ["a", "bc</w>"])
    }
}
