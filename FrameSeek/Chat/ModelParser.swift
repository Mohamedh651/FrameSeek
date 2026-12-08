import Foundation
import FoundationModels

/// Uses Apple's on-device language model (Apple Intelligence) to understand questions
/// the simple rules can't, like "what did I eat at that sushi place". Runs fully on the phone.
/// Falls back to `RuleParser` when Apple Intelligence isn't available.
nonisolated enum ModelParser {
    static var isAvailable: Bool {
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    @Generable
    enum Intent {
        case show, whereWasI, when, count
    }

    @Generable
    struct Parsed {
        @Guide(description: "show = the user wants to see photos. whereWasI = where they were or went. when = when something happened. count = how many photos.")
        var intent: Intent
        @Guide(description: "What should be visible in the photos, in a few plain words, like 'dog on the beach' or 'birthday cake'. Leave empty if the question is only about a date or place.")
        var subject: String
    }

    /// Loads the model ahead of time so the first long question doesn't wait for it.
    static func prewarm() {
        guard isAvailable else { return }
        LanguageModelSession().prewarm()
    }

    static func parse(_ text: String, now: Date = .now) async -> PhotoQuery {
        // Dates come from the rules: they're exact and never made up.
        var query = RuleParser.parse(text, now: now)
        // Short, plain questions ("where was I on Dec 1st", "dogs at the beach") are already
        // understood by the rules. Only longer, unusual wording goes to the model, which is slower.
        let leftoverWords = query.subject.split(separator: " ").count
        guard isAvailable, leftoverWords >= 3 else { return query }
        do {
            let session = LanguageModelSession(instructions: """
                You help someone search their own photo library. Read their question and pick \
                what they want and what should be visible in the photos. Ignore dates and times.
                """)
            let parsed = try await session.respond(to: text, generating: Parsed.self).content
            query.intent = switch parsed.intent {
            case .show: .show
            case .whereWasI: .whereWasI
            case .when: .when
            case .count: .count
            }
            // Strip any question words the model left in
            let subject = RuleParser.subject(from: " " + parsed.subject.lowercased() + " ")
            if !subject.isEmpty {
                query.subject = subject
            } else if query.range != nil {
                query.subject = ""
            }
        } catch {
            // keep the rule-based query
        }
        return query
    }
}
