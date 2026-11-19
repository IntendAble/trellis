/// Normalizes user-entered titles and names.
public enum TitleNormalizer {
    /// Collapses every run of whitespace (including newlines) to one space and trims the ends.
    /// Returns nil when nothing remains.
    public static func normalize(_ raw: String) -> String? {
        let collapsed = raw
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        return collapsed.isEmpty ? nil : collapsed
    }
}
