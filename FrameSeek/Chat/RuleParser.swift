import Foundation

/// Turns a chat question into a `PhotoQuery` with plain rules. Works on every device,
/// and its dates are exact, so they're also used when Apple Intelligence parses the question.
nonisolated enum RuleParser {
    static func parse(_ text: String, now: Date = .now, calendar: Calendar = .current) -> PhotoQuery {
        var s = " " + text.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "?", with: " ")
            .replacingOccurrences(of: ",", with: " ") + " "

        let intent = intent(in: s)
        let date = DateParsing.find(in: s, now: now, calendar: calendar)
        if let matched = date?.matched { s = s.replacingOccurrences(of: matched, with: " ") }

        return PhotoQuery(intent: intent, subject: subject(from: s), range: date?.range, rangeLabel: date?.label)
    }

    static func intent(in s: String) -> PhotoQuery.Intent {
        if s.contains("how many") || s.contains("count") { return .count }
        if s.contains(" where ") { return .whereWasI }
        if s.contains(" when ") || s.contains("last time") { return .when }
        return .show
    }

    /// Words that are about the question, not about what's in the photo.
    private static let filler: Set<String> = [
        "where", "when", "was", "were", "is", "are", "am", "i", "we", "me", "my", "our", "you", "it",
        "how", "many", "much", "count", "show", "find", "see", "saw", "get", "give", "look", "looking",
        "photo", "photos", "picture", "pictures", "pic", "pics", "image", "images", "shot", "shots",
        "of", "the", "a", "an", "on", "in", "at", "from", "to", "for", "during", "with", "and", "any", "all",
        "did", "do", "does", "have", "has", "had", "take", "took", "taken", "go", "went", "been", "be",
        "last", "time", "that", "this", "there", "what", "which", "can", "could", "please", "some", "ever",
        // time words, in case a date wasn't fully removed
        "today", "yesterday", "tonight", "day", "days", "week", "weeks", "month", "months", "year", "years",
        "st", "nd", "rd", "th", "ago", "recently", "lately",
    ]

    private static let timeWords: Set<String> = {
        let cal = Calendar(identifier: .gregorian)
        return Set((cal.monthSymbols + cal.shortMonthSymbols + cal.weekdaySymbols + cal.shortWeekdaySymbols + ["sept"])
            .map { $0.lowercased() })
    }()

    static func subject(from s: String) -> String {
        s.split { !$0.isLetter && $0 != "'" && $0 != "-" }
            .map(String.init)
            .filter { !filler.contains($0) && !timeWords.contains($0) }
            .joined(separator: " ")
    }
}

/// Finds a date or time range in a sentence: "yesterday", "last week", "Dec 1st", "in March", "2025".
nonisolated enum DateParsing {
    struct Found {
        let range: DateInterval
        let label: String
        /// The text that described the date, so it can be removed from the subject.
        let matched: String
    }

    static func find(in s: String, now: Date = .now, calendar cal: Calendar = .current) -> Found? {
        let today = cal.startOfDay(for: now)

        func day(_ d: Date) -> DateInterval { cal.dateInterval(of: .day, for: d)! }
        let keywords: [(String, () -> (DateInterval, String))] = [
            ("today", { (day(today), "today") }),
            ("yesterday", { (day(cal.date(byAdding: .day, value: -1, to: today)!), "yesterday") }),
            ("this week", { (cal.dateInterval(of: .weekOfYear, for: today)!, "this week") }),
            ("last week", { (cal.dateInterval(of: .weekOfYear, for: cal.date(byAdding: .weekOfYear, value: -1, to: today)!)!, "last week") }),
            ("this month", { (cal.dateInterval(of: .month, for: today)!, "this month") }),
            ("last month", { (cal.dateInterval(of: .month, for: cal.date(byAdding: .month, value: -1, to: today)!)!, "last month") }),
            ("this year", { (cal.dateInterval(of: .year, for: today)!, "this year") }),
            ("last year", { (cal.dateInterval(of: .year, for: cal.date(byAdding: .year, value: -1, to: today)!)!, "last year") }),
        ]
        for (word, make) in keywords where s.contains(word) {
            let (range, label) = make()
            return Found(range: range, label: label, matched: word)
        }

        // A specific day: "dec 1st", "december 1 2025", "12/1", "last friday"
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) {
            let ns = s as NSString
            for match in detector.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
                guard var date = match.date else { continue }
                let text = ns.substring(with: match.range)
                // "in march" alone means the whole month, handled below
                guard text.contains(where: \.isNumber) || weekdays.contains(where: text.contains) else { continue }
                // "dec 25" with no year that's still ahead means last year's
                if date > now, !hasYear(text) {
                    date = cal.date(byAdding: .year, value: -1, to: date) ?? date
                }
                let label = date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()
                    .year(cal.isDate(date, equalTo: now, toGranularity: .year) ? .omitted : .defaultDigits))
                return Found(range: day(date), label: label, matched: text)
            }
        }

        // A whole month: "in march", "march 2025"
        let months = cal.monthSymbols.map { $0.lowercased() }
        let short = cal.shortMonthSymbols.map { $0.lowercased() }
        let pattern = #"\b(\#((months + short).joined(separator: "|")))\b\.?(\s+(\d{4}))?"#
        if let re = try? NSRegularExpression(pattern: pattern),
           let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
           let nameRange = Range(m.range(at: 1), in: s) {
            let name = String(s[nameRange])
            let month = (months.firstIndex(of: name) ?? short.firstIndex(of: name) ?? 0) + 1
            var year = cal.component(.year, from: now)
            if let yr = Range(m.range(at: 3), in: s), let y = Int(s[yr]) {
                year = y
            } else if month > cal.component(.month, from: now) {
                year -= 1
            }
            if let start = cal.date(from: DateComponents(year: year, month: month, day: 1)),
               let range = cal.dateInterval(of: .month, for: start),
               let whole = Range(m.range, in: s) {
                let label = start.formatted(.dateTime.month(.wide).year())
                return Found(range: range, label: label, matched: String(s[whole]))
            }
        }

        // A whole year: "in 2025"
        if let re = try? NSRegularExpression(pattern: #"\b(19|20)\d{2}\b"#),
           let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
           let r = Range(m.range, in: s), let year = Int(s[r]),
           let start = cal.date(from: DateComponents(year: year, month: 1, day: 1)),
           let range = cal.dateInterval(of: .year, for: start) {
            return Found(range: range, label: String(year), matched: String(s[r]))
        }
        return nil
    }

    private static let weekdays = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]

    private static func hasYear(_ text: String) -> Bool {
        text.range(of: #"\b(19|20)\d{2}\b"#, options: .regularExpression) != nil
    }
}
