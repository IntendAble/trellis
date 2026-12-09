import Foundation

/// `#Name` tags typed in a title set the task's category (BC-CAT-3).
///
/// A tag starts with `#` at the start of the text or after whitespace, followed by a category's name (ignoring case,
/// as `CategoryCatalog` compares names), then the end of the text, whitespace or sentence punctuation. Text that matches no
/// category is never touched, so `C#`, `#1` and `Issue #42` stay as typed.
public enum CategoryTag {
    public struct Parsed: Equatable, Sendable {
        public let title: String
        public let categoryID: UUID?

        public init(title: String, categoryID: UUID?) {
            self.title = title
            self.categoryID = categoryID
        }
    }

    /// Removes every matched tag (with the whitespace before it) and returns the last match's category. With no
    /// match, or when only tags were typed, returns the text unchanged and no category.
    public static func parse(_ text: String, categories: [Category]) -> Parsed {
        let chars = Array(text)
        var matches: [(range: Range<Int>, id: UUID)] = []
        var index = 0
        while index < chars.count {
            if isTagStart(chars, at: index), let match = longestMatch(chars, after: index, categories: categories) {
                let end = index + 1 + match.length
                matches.append((index..<end, match.id))
                index = end
            } else {
                index += 1
            }
        }
        let unchanged = Parsed(title: text, categoryID: nil)
        guard let last = matches.last else { return unchanged }

        var kept: [Character] = []
        var cursor = 0
        for match in matches {
            kept.append(contentsOf: chars[cursor..<match.range.lowerBound])
            while let tail = kept.last, tail.isWhitespace { kept.removeLast() }
            cursor = match.range.upperBound
        }
        kept.append(contentsOf: chars[cursor...])
        guard let title = TitleNormalizer.normalize(String(kept)) else { return unchanged }
        return Parsed(title: title, categoryID: last.id)
    }

    /// Categories, in the given order and at most `limit`, whose name starts with the tag being typed at the end of
    /// `text`. Empty when the text doesn't end in a tag.
    public static func suggestions(for text: String, categories: [Category], limit: Int = 5) -> [Category] {
        guard let partial = partialTag(in: text) else { return [] }
        let matching = categories.filter {
            partial.isEmpty || $0.name.range(of: partial, options: [.caseInsensitive, .anchored]) != nil
        }
        return Array(matching.prefix(limit))
    }

    /// Replaces the tag being typed at the end of `text` with `#‹name› `.
    public static func complete(_ text: String, with category: Category) -> String {
        let chars = Array(text)
        guard let start = lastTagStart(chars) else { return text }
        return String(chars[..<start]) + "#" + category.name + " "
    }

    // MARK: - Private

    /// Sentence punctuation that may follow a tag. Word punctuation (`-`, `'`, `/`, `_`, `#`, `@`) continues a word,
    /// so `#work-log` or `#Work's` is text, not a tag.
    private static let tagEnds: Set<Character> = [".", ",", ";", ":", "!", "?", ")", "]", "}", "\"", "”", "»"]

    private static func isTagStart(_ chars: [Character], at index: Int) -> Bool {
        chars[index] == "#" && (index == 0 || chars[index - 1].isWhitespace)
    }

    /// The longest category name right after the `#` at `index`, ending at a word boundary.
    private static func longestMatch(_ chars: [Character], after index: Int, categories: [Category])
        -> (length: Int, id: UUID)? {
        let rest = chars[(index + 1)...]
        var best: (length: Int, id: UUID)?
        for category in categories {
            let length = category.name.count
            guard length > 0, rest.count >= length, length > (best?.length ?? 0) else { continue }
            let candidate = String(rest.prefix(length))
            guard candidate.compare(category.name, options: .caseInsensitive) == .orderedSame else { continue }
            let next = index + 1 + length
            if next < chars.count, !chars[next].isWhitespace, !tagEnds.contains(chars[next]) { continue }
            best = (length, category.id)
        }
        return best
    }

    private static func lastTagStart(_ chars: [Character]) -> Int? {
        chars.indices.last { isTagStart(chars, at: $0) }
    }

    /// The text after the last tag start, or nil when there is none.
    private static func partialTag(in text: String) -> String? {
        let chars = Array(text)
        guard let start = lastTagStart(chars) else { return nil }
        return String(chars[(start + 1)...])
    }
}
