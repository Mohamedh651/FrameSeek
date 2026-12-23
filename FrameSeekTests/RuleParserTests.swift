import Foundation
import Testing
@testable import FrameSeek

struct RuleParserTests {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "en_US")
        return c
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func parse(_ text: String) -> PhotoQuery {
        RuleParser.parse(text, now: date(2026, 6, 15).addingTimeInterval(12 * 3600), calendar: calendar)
    }

    @Test(arguments: [
        ("Where was I on December 1 2025?", PhotoQuery.Intent.whereWasI),
        ("When did I last see snow?", .when),
        ("How many photos of dogs do I have?", .count),
        ("Show me food from last month", .show),
    ])
    func findsTheIntent(text: String, expected: PhotoQuery.Intent) {
        #expect(parse(text).intent == expected)
    }

    @Test func keepsOnlyWhatShouldBeInThePhoto() {
        #expect(parse("How many photos of dogs do I have?").subject == "dogs")
        #expect(parse("Show me food from last month").subject == "food")
        #expect(parse("Where was I yesterday?").subject.isEmpty)
    }

    @Test func lastMonthIsTheWholePreviousMonth() {
        #expect(parse("food from last month").range == DateInterval(start: date(2026, 5, 1), end: date(2026, 6, 1)))
    }

    @Test func aSpecificDateIsThatOneDay() {
        let range = parse("Where was I on December 1 2025?").range
        #expect(range == DateInterval(start: date(2025, 12, 1), end: date(2025, 12, 2)))
    }

    @Test func aMonthStillAheadMeansLastYear() {
        #expect(parse("photos in november").range?.start == date(2025, 11, 1))
        #expect(parse("photos in march").range?.start == date(2026, 3, 1))
    }

    @Test func aYearCoversTheWholeYear() {
        #expect(parse("beach in 2024").range == DateInterval(start: date(2024, 1, 1), end: date(2025, 1, 1)))
    }
}
