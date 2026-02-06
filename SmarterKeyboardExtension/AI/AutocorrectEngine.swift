import Foundation

// MARK: - Autocorrect Result

struct AutocorrectResult {
    let original: String
    let corrected: String
    let confidence: Double
    let correctionType: CorrectionType

    var shouldAutoApply: Bool {
        confidence >= 0.85
    }

    enum CorrectionType: String {
        case typo              // Keyboard proximity error
        case transposition     // Swapped adjacent characters
        case deletion          // Missing character
        case insertion         // Extra character
        case substitution      // Wrong character
        case phonetic          // Sounds-like match
        case splitWord         // "alot" -> "a lot"
        case mergeWord         // "to day" -> "today"
        case capitalization    // Case correction
        case doubleChar        // "helllo" -> "hello"
        case none
    }
}

// MARK: - Autocorrect Engine

/// Advanced autocorrect engine using multiple error models:
///
/// 1. **Edit Distance (Damerau-Levenshtein)**: Catches insertions, deletions,
///    substitutions, and transpositions.
///
/// 2. **Keyboard Proximity Model**: Knows which keys are adjacent on QWERTY
///    and weights substitutions by physical distance.
///
/// 3. **Phonetic Model**: Uses a custom Soundex/Metaphone hybrid to catch
///    "sounds-like" errors (e.g., "definately" -> "definitely").
///
/// 4. **Common Misspelling Database**: Instant lookup for known problem words.
///
/// 5. **Context-Aware Ranking**: Uses the language model to pick the most
///    likely correction given surrounding words.
///
/// 6. **Split/Merge Detection**: Catches accidentally joined or split words.
final class AutocorrectEngine {

    private let languageModel: LanguageModel

    // MARK: - QWERTY Layout Model

    /// Key positions on a standard QWERTY keyboard (row, column) for distance calculation.
    private let keyPositions: [Character: (row: Double, col: Double)] = {
        var positions: [Character: (Double, Double)] = [:]
        let rows: [[Character]] = [
            ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
            ["a", "s", "d", "f", "g", "h", "j", "k", "l"],
            ["z", "x", "c", "v", "b", "n", "m"]
        ]
        for (r, row) in rows.enumerated() {
            let offset: Double = r == 1 ? 0.25 : (r == 2 ? 0.75 : 0.0)
            for (c, key) in row.enumerated() {
                positions[key] = (Double(r), Double(c) + offset)
            }
        }
        return positions
    }()

    /// Common misspellings -> correct spelling (Romanian)
    private let commonMisspellings: [String: String] = RomanianCorpus.commonMisspellings

    /// Diacritics corrections: words without diacritics -> proper Romanian form
    private let diacriticsCorrections: [String: String] = RomanianCorpus.diacriticsMap

    /// Known compound words that people often split (Romanian)
    private let compoundWords: [String: String] = [
        "de ce": "de ce", // keep as is
        "de la": "de la",
        "to day": "today", "to night": "tonight", "to morrow": "tomorrow",
        "in tr un": "într-un", "in tr o": "într-o",
        "nici o data": "niciodată", "nici un": "niciunul",
        "de aceea": "de aceea", "in ciuda": "în ciuda",
        "cu toate": "cu toate", "din nou": "din nou",
        "de obicei": "de obicei", "in sfarsit": "în sfârșit",
        "in schimb": "în schimb", "de altfel": "de altfel",
        "in general": "în general", "pe langa": "pe lângă",
    ]

    // MARK: - Phonetic Model

    /// Phonetic groups: characters that sound similar and are commonly confused
    private let phoneticGroups: [[Character]] = [
        ["f", "v"],                    // labiodental fricatives
        ["s", "z", "c"],              // sibilants
        ["t", "d"],                    // alveolar stops
        ["p", "b"],                    // bilabial stops
        ["k", "g", "c", "q"],         // velar stops
        ["m", "n"],                    // nasals
        ["i", "e"],                    // front vowels
        ["o", "u"],                    // back vowels
        ["a", "e"],                    // open vowels
    ]

    init(languageModel: LanguageModel) {
        self.languageModel = languageModel
    }

    // MARK: - Main Correction API

    /// Attempt to correct a word, returning the best correction if one is found.
    func correct(
        word: String,
        previousWords: [String] = [],
        contextType: LanguageModel.InputContext = .general
    ) -> AutocorrectResult {
        guard SharedDefaults.autocorrectEnabled else {
            return AutocorrectResult(original: word, corrected: word, confidence: 0, correctionType: .none)
        }

        let lower = word.lowercased()

        // Skip very short words and numbers
        guard lower.count >= 2, !lower.allSatisfy(\.isNumber) else {
            return AutocorrectResult(original: word, corrected: word, confidence: 0, correctionType: .none)
        }

        // If the word is already known and common, no correction needed
        if languageModel.isKnownWord(lower) && languageModel.wordProbability(lower) > 0.0001 {
            return AutocorrectResult(original: word, corrected: word, confidence: 1.0, correctionType: .none)
        }

        // 1. Check common misspellings database (instant, high confidence)
        if let correct = commonMisspellings[lower] {
            return AutocorrectResult(
                original: word, corrected: applyCase(from: word, to: correct),
                confidence: 0.98, correctionType: .typo
            )
        }

        // 1b. Check diacritics corrections (Romanian-specific)
        if let diacritical = diacriticsCorrections[lower], diacritical != lower {
            return AutocorrectResult(
                original: word, corrected: applyCase(from: word, to: diacritical),
                confidence: 0.90, correctionType: .substitution
            )
        }

        // 2. Check for doubled characters: "helllo" -> "hello"
        if let deduped = fixDoubleChars(lower), languageModel.isKnownWord(deduped) {
            return AutocorrectResult(
                original: word, corrected: applyCase(from: word, to: deduped),
                confidence: 0.92, correctionType: .doubleChar
            )
        }

        // 3. Generate candidates via edit distance
        var candidates = generateCandidates(for: lower)

        // 4. Score candidates using language model + error model
        let scored = scoreCandidates(candidates: &candidates, original: lower, previousWords: previousWords)

        // Return the best correction
        if let best = scored.first, best.confidence > 0.5 {
            return AutocorrectResult(
                original: word,
                corrected: applyCase(from: word, to: best.word),
                confidence: best.confidence,
                correctionType: best.type
            )
        }

        return AutocorrectResult(original: word, corrected: word, confidence: 0, correctionType: .none)
    }

    /// Get multiple correction suggestions (for the suggestion bar).
    func suggestions(
        for word: String,
        previousWords: [String] = [],
        limit: Int = 3
    ) -> [AutocorrectResult] {
        let lower = word.lowercased()
        guard lower.count >= 2 else { return [] }

        var candidates = generateCandidates(for: lower)
        let scored = scoreCandidates(candidates: &candidates, original: lower, previousWords: previousWords)

        return scored.prefix(limit).map { candidate in
            AutocorrectResult(
                original: word,
                corrected: applyCase(from: word, to: candidate.word),
                confidence: candidate.confidence,
                correctionType: candidate.type
            )
        }
    }

    /// Check if merging the last two words makes a valid compound word.
    func checkMerge(word1: String, word2: String) -> String? {
        let combined = "\(word1.lowercased()) \(word2.lowercased())"
        return compoundWords[combined]
    }

    // MARK: - Candidate Generation

    private struct CorrectionCandidate {
        let word: String
        let editDistance: Int
        let type: AutocorrectResult.CorrectionType
        var confidence: Double = 0
    }

    /// Generate correction candidates using edit distance operations.
    private func generateCandidates(for word: String) -> [CorrectionCandidate] {
        var candidates: [CorrectionCandidate] = []
        let chars = Array(word)

        // Transpositions (swap adjacent characters)
        for i in 0..<(chars.count - 1) {
            var modified = chars
            modified.swapAt(i, i + 1)
            let candidate = String(modified)
            if languageModel.isKnownWord(candidate) {
                candidates.append(CorrectionCandidate(
                    word: candidate, editDistance: 1, type: .transposition
                ))
            }
        }

        // Deletions (remove one character)
        for i in 0..<chars.count {
            var modified = chars
            modified.remove(at: i)
            let candidate = String(modified)
            if languageModel.isKnownWord(candidate) {
                candidates.append(CorrectionCandidate(
                    word: candidate, editDistance: 1, type: .insertion
                ))
            }
        }

        // Insertions (add one character)
        let alphabet = "abcdefghijklmnopqrstuvwxyz'"
        for i in 0...chars.count {
            for ch in alphabet {
                var modified = chars
                modified.insert(ch, at: i)
                let candidate = String(modified)
                if languageModel.isKnownWord(candidate) {
                    candidates.append(CorrectionCandidate(
                        word: candidate, editDistance: 1, type: .deletion
                    ))
                }
            }
        }

        // Substitutions (replace one character)
        for i in 0..<chars.count {
            for ch in alphabet where ch != chars[i] {
                var modified = chars
                modified[i] = ch
                let candidate = String(modified)
                if languageModel.isKnownWord(candidate) {
                    let isProximity = keyDistance(chars[i], ch) <= 1.5
                    candidates.append(CorrectionCandidate(
                        word: candidate, editDistance: 1,
                        type: isProximity ? .typo : .substitution
                    ))
                }
            }
        }

        // Edit distance 2 (only if no distance-1 candidates found or word is long enough)
        if candidates.isEmpty && word.count >= 4 {
            candidates.append(contentsOf: editDistance2Candidates(for: word))
        }

        // Phonetic matches
        let phoneticCandidates = findPhoneticMatches(for: word)
        candidates.append(contentsOf: phoneticCandidates)

        // Deduplicate
        var seen = Set<String>()
        candidates = candidates.filter { seen.insert($0.word).inserted }

        return candidates
    }

    /// Generate edit-distance-2 candidates (more expensive, used as fallback).
    private func editDistance2Candidates(for word: String) -> [CorrectionCandidate] {
        var candidates: [CorrectionCandidate] = []
        let chars = Array(word)

        // Only try the most common edit-2 patterns to keep it fast:
        // Two transpositions, or one transposition + one substitution with nearby keys

        // Double transposition
        for i in 0..<(chars.count - 1) {
            var modified1 = chars
            modified1.swapAt(i, i + 1)
            for j in 0..<(modified1.count - 1) where j != i {
                var modified2 = modified1
                modified2.swapAt(j, j + 1)
                let candidate = String(modified2)
                if languageModel.isKnownWord(candidate) {
                    candidates.append(CorrectionCandidate(
                        word: candidate, editDistance: 2, type: .transposition
                    ))
                }
            }
        }

        // Limit to avoid performance issues
        return Array(candidates.prefix(20))
    }

    // MARK: - Scoring

    /// Score candidates using a combination of edit distance, keyboard proximity,
    /// phonetic similarity, and language model probability.
    private func scoreCandidates(
        candidates: inout [CorrectionCandidate],
        original: String,
        previousWords: [String]
    ) -> [CorrectionCandidate] {
        for i in 0..<candidates.count {
            var c = candidates[i]

            // Base score from language model probability
            let lmProb = languageModel.wordProbability(c.word)
            var score = min(lmProb * 100, 0.5) // Normalize to 0..0.5

            // Edit distance penalty
            score *= (c.editDistance == 1) ? 1.0 : 0.6

            // Keyboard proximity bonus for typo corrections
            if c.type == .typo {
                score *= 1.3
            }

            // Transposition bonus (very common error)
            if c.type == .transposition {
                score *= 1.2
            }

            // Length similarity bonus
            let lenDiff = abs(original.count - c.word.count)
            if lenDiff == 0 {
                score *= 1.1
            }

            // Context boost from bigram probability
            if let prev = previousWords.last?.lowercased() {
                let contextPredictions = languageModel.predict(
                    prefix: String(c.word.prefix(2)),
                    previousWords: [prev],
                    limit: 20
                )
                if contextPredictions.contains(where: { $0.word == c.word }) {
                    score *= 1.5
                }
            }

            // Normalize confidence to 0..1
            c.confidence = min(max(score, 0), 1.0)
            candidates[i] = c
        }

        candidates.sort { $0.confidence > $1.confidence }
        return candidates
    }

    // MARK: - Keyboard Distance

    /// Calculate physical distance between two keys on QWERTY keyboard.
    private func keyDistance(_ a: Character, _ b: Character) -> Double {
        guard let posA = keyPositions[a], let posB = keyPositions[b] else { return 10 }
        let dr = posA.row - posB.row
        let dc = posA.col - posB.col
        return sqrt(dr * dr + dc * dc)
    }

    // MARK: - Phonetic Matching

    /// Find words that sound similar using a simplified phonetic encoding.
    private func findPhoneticMatches(for word: String) -> [CorrectionCandidate] {
        let encoding = phoneticEncode(word)
        var matches: [CorrectionCandidate] = []

        // Check a subset of dictionary words with similar phonetic encoding
        let prefixWords = languageModel.wordsWithPrefix(String(word.prefix(1)), limit: 200)
        for candidate in prefixWords {
            if candidate == word { continue }
            let candidateEncoding = phoneticEncode(candidate)
            if candidateEncoding == encoding && candidate != word {
                matches.append(CorrectionCandidate(
                    word: candidate, editDistance: 1, type: .phonetic
                ))
            }
        }

        return matches
    }

    /// Simple phonetic encoding (Metaphone-inspired).
    private func phoneticEncode(_ word: String) -> String {
        var result = ""
        let chars = Array(word.lowercased())

        var i = 0
        while i < chars.count {
            let ch = chars[i]

            // Drop duplicate adjacent consonants
            if i > 0 && ch == chars[i - 1] && !"aeiou".contains(ch) {
                i += 1
                continue
            }

            // Encode consonant clusters
            switch ch {
            case "c":
                if i + 1 < chars.count && "eiy".contains(chars[i + 1]) {
                    result.append("S")
                } else {
                    result.append("K")
                }
            case "g":
                if i + 1 < chars.count && "eiy".contains(chars[i + 1]) {
                    result.append("J")
                } else {
                    result.append("K")
                }
            case "p":
                if i + 1 < chars.count && chars[i + 1] == "h" {
                    result.append("F")
                    i += 1
                } else {
                    result.append("P")
                }
            case "s":
                if i + 1 < chars.count && chars[i + 1] == "h" {
                    result.append("X")
                    i += 1
                } else {
                    result.append("S")
                }
            case "t":
                if i + 1 < chars.count && chars[i + 1] == "h" {
                    result.append("0") // theta
                    i += 1
                } else {
                    result.append("T")
                }
            case "w", "h":
                // Drop w and h in certain positions
                if i == 0 {
                    result.append(String(ch).uppercased().first!)
                }
            case "a", "e", "i", "o", "u":
                // Only keep first vowel
                if i == 0 {
                    result.append(String(ch).uppercased().first!)
                }
            case "x":
                result.append("K")
                result.append("S")
            default:
                result.append(String(ch).uppercased().first!)
            }

            i += 1
        }

        return result
    }

    // MARK: - Double Character Fix

    /// Fix words with accidentally repeated characters: "helllo" -> "hello"
    private func fixDoubleChars(_ word: String) -> String? {
        let chars = Array(word)
        guard chars.count >= 3 else { return nil }

        for i in 0..<(chars.count - 2) {
            if chars[i] == chars[i + 1] && chars[i] == chars[i + 2] {
                // Found triple, try removing one
                var fixed = chars
                fixed.remove(at: i)
                let candidate = String(fixed)
                if languageModel.isKnownWord(candidate) {
                    return candidate
                }
            }
        }

        // Also try removing each doubled letter
        for i in 0..<(chars.count - 1) {
            if chars[i] == chars[i + 1] {
                var fixed = chars
                fixed.remove(at: i)
                let candidate = String(fixed)
                if languageModel.isKnownWord(candidate) && !languageModel.isKnownWord(word) {
                    return candidate
                }
            }
        }

        return nil
    }

    // MARK: - Case Preservation

    /// Apply the casing pattern of the original word to the corrected word.
    private func applyCase(from original: String, to corrected: String) -> String {
        if original == original.uppercased() && original.count > 1 {
            return corrected.uppercased()
        }
        if original.first?.isUppercase == true {
            return corrected.prefix(1).uppercased() + corrected.dropFirst()
        }
        return corrected
    }
}
