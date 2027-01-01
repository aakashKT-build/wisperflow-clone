import Foundation

/// Lays out a transcript: counted items become a numbered list, and direct speech gets quotation marks.
/// It changes only punctuation, capitals and line breaks. Counting words become list numbers.
enum TextFormat {
    static func apply(_ text: String) -> String {
        list(text).components(separatedBy: "\n").map(quotes).joined(separator: "\n")
    }

    // MARK: Lists

    private static let numbers = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
                                  "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen",
                                  "eighteen", "nineteen", "twenty"]
    // A number counts as a marker only at the start of a phrase: “: one, open the door, two, go in”.
    // Saying “number” is explicit enough to work mid-phrase: “we need number one milk”, but not “the number one reason”.
    private static let marker = regex(
        "(?:(?:^|[.,:;!?…\\n])\\s*(?:and\\s+|then\\s+)?|" +
        "(?<!\\b(?:the|my|our|your|his|her|their|its|a|is|are|was)\\s)\\b(?:(?:and|then)\\s+)?(?=number\\s))((?:number|step|point|item)\\s+)?(" + numbers.joined(separator: "|") +
        "|1[0-9]|20|[1-9])(?![\\w'’%-]|[.:,]\\d)(\\s*[.,:;)])?")

    private struct Marker {
        let number: Int
        let range: NSRange
        /// The text or a sentence starts here.
        let isOpening: Bool
        /// A pause after the number or a sentence break before it, which “I have one dog, two cats” lacks.
        let isClear: Bool
        let hasPauseAfter: Bool
    }

    private static func list(_ text: String) -> String {
        let source = text as NSString
        let found = marker.matches(in: text, range: NSRange(location: 0, length: source.length)).map { match in
            let word = source.substring(with: match.range(at: 2)).lowercased()
            let paused = match.range(at: 3).location != NSNotFound
            let opening = match.range.location == 0 ||
                ".:;!?…\n".contains(source.substring(with: match.range).first!)
            return Marker(number: Int(word) ?? numbers.firstIndex(of: word)! + 1, range: match.range,
                          isOpening: opening, isClear: paused || (opening && match.range.location > 0) || match.range(at: 1).location != NSNotFound,
                          hasPauseAfter: paused)
        }
        for start in found.indices where found[start].number == 1 {
            var markers = [found[start]]
            for next in found[(start + 1)...] {
                if next.number == markers.count + 2,
                   let missed = misheard(markers.count + 1, in: text, after: markers.last!, before: next) {
                    markers.append(missed)
                }
                if next.number == markers.count + 1 { markers.append(next) }
            }
            guard markers.count >= 3 ? markers[0].isOpening || markers.filter(\.isClear).count >= 2
                    : markers.count == 2 && markers.allSatisfy(\.hasPauseAfter) else { continue }
            // shortcut: the last item runs to the end of the text, until speech can mark the end of a list.
            let items = markers.indices.map { index -> String in
                let from = NSMaxRange(markers[index].range)
                let to = index + 1 < markers.count ? markers[index + 1].range.location : source.length
                return capitalized(trim(source.substring(with: NSRange(location: from, length: to - from))))
            }
            guard !items.contains(where: \.isEmpty) else { continue }
            var lines = items.enumerated().map { "\($0.offset + 1). \($0.element)" }
            let intro = trim(source.substring(to: markers[0].range.location))
            if !intro.isEmpty { lines.insert(intro + ("?!".contains(intro.last!) ? "" : ":"), at: 0) }
            return lines.joined(separator: "\n")
        }
        return text
    }

    /// The speech model can write “two” as “to” and “four” as “for”. When the numbers on both sides are present
    /// and only one such word lies between them, it is the missing number.
    private static func misheard(_ number: Int, in text: String, after: Marker, before: Marker) -> Marker? {
        guard let sound = [2: "too?", 4: "for"][number] else { return nil }
        let from = NSMaxRange(after.range)
        let hits = regex("[\\s,.]*\\b\(sound)\\b[\\s,.]*")
            .matches(in: text, range: NSRange(location: from, length: before.range.location - from))
        guard hits.count == 1 else { return nil }
        return Marker(number: number, range: hits[0].range, isOpening: false, isClear: false, hasPauseAfter: false)
    }

    private static func trim(_ text: String) -> String {
        text.trimmingCharacters(in: CharacterSet(charactersIn: " \n\t.,:;…"))
    }

    // MARK: Quotes

    private static let speech = regex(
        "(?<![\\w])(said|says|asked|asks|replied|answered|shouted|(?:told|asked)\\s+(?:me|him|her|us|them))" +
        "(?:\\s*[,:]\\s*+|\\s+(?=(?:hi|hello|hey)\\b[\\s,]+" +
        "(?!(?:to|and|but|when|as|then|before|after|again|back|from|for|in|at|on|with)\\b)\\w+[\\s,]+\\w))" +
        "([^\"“”.?!]+[.?!…]*)")
    // “As I said, …” and “he said, however, …” are not direct speech.
    private static let notSpeaker = regex("\\b(as|like|that|what|when|after|because|if|than|once|while|having|being)\\b")
    private static let notSpeech = regex("^(that|but|and|however|whether|if|to|so|which|though|he|she|they)\\b")

    private static func quotes(_ text: String) -> String {
        // The speech model sometimes writes «…» around direct speech.
        var result = text.replacingOccurrences(of: "«\\s*|\\s*»|[“”]", with: "\"", options: .regularExpression)
        let source = result as NSString
        for match in speech.matches(in: result, range: NSRange(location: 0, length: source.length)).reversed() {
            let before = source.substring(to: match.range.location)
            let clause = before.components(separatedBy: CharacterSet(charactersIn: ".?!")).last ?? ""
            let words = source.substring(with: match.range(at: 2))
            guard before.filter({ $0 == "\"" }).count.isMultiple(of: 2),
                  !clause.trimmingCharacters(in: .whitespaces).isEmpty,
                  !matches(notSpeaker, clause), !matches(notSpeech, words) else { continue }
            let verb = source.substring(with: match.range(at: 1))
            result = (result as NSString).replacingCharacters(
                in: match.range, with: "\(verb), \"\(capitalized(words.trimmingCharacters(in: .whitespaces)))\"")
        }
        return result
    }

    // MARK: Helpers

    private static func capitalized(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    private static func matches(_ pattern: NSRegularExpression, _ text: String) -> Bool {
        pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: .caseInsensitive)
    }
}
