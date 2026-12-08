import Foundation

/// A chat question turned into something FrameSeek can look up.
nonisolated struct PhotoQuery: Equatable {
    enum Intent: Equatable {
        /// "show me the dog at the beach", "photos from last month"
        case show
        /// "where was I on Dec 1st?"
        case whereWasI
        /// "when was I last at the beach?"
        case when
        /// "how many photos of my cat do I have?"
        case count
    }

    var intent: Intent
    /// What should be visible in the photo, e.g. "dog at the beach". Empty if the question is only about time.
    var subject: String
    /// The time the question is about, if any.
    var range: DateInterval?
    /// How to say that time back to the user, e.g. "Monday, Dec 1".
    var rangeLabel: String?
}
