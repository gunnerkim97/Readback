import Foundation

enum SourceFilter: String, CaseIterable, Identifiable {
    case all, images, pdf
    var id: String { rawValue }
}

struct Match: Identifiable, Sendable {
    let page: LibraryPage
    let score: Int
    let selected: Int
    let rows: [Int]
    func contains(_ index: Int) -> Bool {
        // Rows are sorted in reading order. Dense pages can have thousands.
        var lower = 0, upper = rows.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if rows[middle] < index { lower = middle + 1 }
            else { upper = middle }
        }
        return lower < rows.count && rows[lower] == index
    }
    var id: UUID { page.id }
}

struct Lookup: Sendable {
    enum Problem { case tooLong, emptyQuote }
    let problem: Problem?
    let terms: [String]
    let phrase: String

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                     locale: Locale(identifier: "en_US_POSIX"))
            .precomposedStringWithCanonicalMapping
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    init(_ query: String) {
        guard query.utf8.prefix(1025).count <= 1024 else {
            terms = []; phrase = ""; problem = .tooLong
            return
        }
        let normalized = Self.fold(query)
        let quoted = normalized.count >= 2 &&
            ((normalized.hasPrefix("\"") && normalized.hasSuffix("\"")) ||
             (normalized.hasPrefix("“") && normalized.hasSuffix("”")))
        phrase = quoted ? String(normalized.dropFirst().dropLast()).trimmingCharacters(in:.whitespaces) : normalized
        let parts = quoted ? [phrase] : phrase.components(separatedBy: " ")
        var seen = Set<String>()
        let unique = parts.filter { !$0.isEmpty && seen.insert($0).inserted }
        problem = quoted && phrase.isEmpty ? .emptyQuote : unique.count > 32 ? .tooLong : nil
        terms = problem == nil ? unique : []
    }

    func search(_ pages: [LibraryPage], filter: SourceFilter) throws -> [Match] {
        guard problem == nil else { return [] }
        var results = [Match]()
        for page in pages {
            try Task.checkCancellation()
            if (filter == .pdf && !page.pdf) || (filter == .images && page.pdf) { continue }
            if terms.isEmpty {
                results.append(Match(page: page, score: 0, selected: 0, rows: []))
                continue
            }
            guard terms.allSatisfy({ page.folded.contains($0) || page.filename.contains($0) }) else { continue }
            var best = 0, selected = 0
            var found = [Int]()
            for (n, line) in page.lines.enumerated() {
                if n % 64 == 0 { try Task.checkCancellation() }
                let count = terms.reduce(0) { $0 + (line.folded.contains($1) ? 1 : 0) }
                guard count > 0 else { continue }
                found.append(n)
                let bonus = line.folded == phrase ? 1000 : (line.folded.contains(phrase) ? 500 : 0)
                let value = 100 * count + bonus + Int(line.confidence * 10)
                if value > best { best = value; selected = n }
            }
            let score = best + min(found.count, 20) + (page.filename.contains(phrase) ? 3 : 0)
            results.append(Match(page: page, score: score, selected: selected, rows: found))
        }
        return results.sorted {
            if $0.score != $1.score { return $0.score > $1.score }
            if $0.page.name != $1.page.name {
                return $0.page.name.localizedStandardCompare($1.page.name) == .orderedAscending
            }
            if $0.page.url != $1.page.url {
                return ($0.page.url?.path ?? "") < ($1.page.url?.path ?? "")
            }
            return $0.page.number < $1.page.number
        }
    }

    func snippet(_ source: String) -> String {
        guard source.count > 100 else { return source }
        let plain = source.startIndex
        let start = terms.compactMap {
            source.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive])?.lowerBound
        }.min() ?? plain
        let left = source.index(start, offsetBy: -24, limitedBy: plain) ?? plain
        let text = source[left...].prefix(100)
        return (left == plain ? "" : "…") + String(text) + (text.endIndex == source.endIndex ? "" : "…")
    }
}
