import Foundation

// MARK: - Scored Candidate

/// A word candidate with a composite score from multiple AI signals.
struct ScoredCandidate: Comparable {
    let word: String
    let score: Double
    let source: CandidateSource

    static func < (lhs: ScoredCandidate, rhs: ScoredCandidate) -> Bool {
        lhs.score < rhs.score
    }

    enum CandidateSource: String {
        case unigram
        case bigram
        case trigram
        case userLearned
        case autocorrect
        case contextual
    }
}

// MARK: - N-Gram Language Model

/// A lightweight on-device language model combining unigram, bigram, and trigram
/// frequencies with recency weighting and contextual boosting.
///
/// Architecture:
/// - Unigram layer: base word frequencies from Romanian corpus
/// - Bigram layer: P(word | previous_word) transition probabilities
/// - Trigram layer: P(word | prev2, prev1) for deeper context
/// - User layer: learned frequencies that adapt to the user over time
/// - Recency layer: exponential decay boost for recently typed words
/// - Contextual layer: domain detection (URL, email, code) for specialized vocabulary
/// - Diacritics layer: maps non-diacritical input to proper Romanian forms
final class LanguageModel {

    // MARK: - Storage

    /// Unigram log-probabilities: word -> ln(frequency)
    private var unigramLogProbs: [String: Double] = [:]

    /// Bigram conditional probabilities: "prev" -> [(word, prob)]
    private var bigramProbs: [String: [(String, Double)]] = [:]

    /// Trigram conditional probabilities: "prev2|prev1" -> [(word, prob)]
    private var trigramProbs: [String: [(String, Double)]] = [:]

    /// User-learned word frequencies (persisted)
    private var userFrequencies: [String: Int] = [:]

    /// Recently typed words with timestamps for recency boosting
    private var recentWords: [(word: String, timestamp: Date)] = []

    /// Maximum number of recent words to track
    private let maxRecentWords = 200

    /// Diacritics map for Romanian
    private var diacriticsMap: [String: String] = [:]

    /// Interpolation weights for combining model layers
    private let unigramWeight: Double = 0.15
    private let bigramWeight: Double = 0.35
    private let trigramWeight: Double = 0.30
    private let userWeight: Double = 0.15
    private let recencyWeight: Double = 0.05

    // MARK: - Initialization

    init() {
        loadBuiltInCorpus()
        loadUserData()
    }

    // MARK: - Predictions

    /// Generate top-N word predictions given context.
    func predict(
        prefix: String,
        previousWords: [String],
        limit: Int = 3,
        contextType: InputContext = .general
    ) -> [ScoredCandidate] {
        let lowerPrefix = prefix.lowercased()
        let prev1 = previousWords.last?.lowercased()
        let prev2 = previousWords.count >= 2 ? previousWords[previousWords.count - 2].lowercased() : nil

        var candidateScores: [String: Double] = [:]
        var candidateSources: [String: ScoredCandidate.CandidateSource] = [:]

        // Layer 1: Unigram candidates
        for (word, logProb) in unigramLogProbs {
            if !lowerPrefix.isEmpty && !word.hasPrefix(lowerPrefix) { continue }
            let prob = exp(logProb)
            candidateScores[word, default: 0] += prob * unigramWeight
            candidateSources[word] = .unigram
        }

        // Layer 2: Bigram candidates
        if let p1 = prev1, let transitions = bigramProbs[p1] {
            for (word, prob) in transitions {
                if !lowerPrefix.isEmpty && !word.hasPrefix(lowerPrefix) { continue }
                candidateScores[word, default: 0] += prob * bigramWeight
                candidateSources[word] = .bigram
            }
        }

        // Layer 3: Trigram candidates
        if let p1 = prev1, let p2 = prev2 {
            let key = "\(p2)|\(p1)"
            if let transitions = trigramProbs[key] {
                for (word, prob) in transitions {
                    if !lowerPrefix.isEmpty && !word.hasPrefix(lowerPrefix) { continue }
                    candidateScores[word, default: 0] += prob * trigramWeight
                    candidateSources[word] = .trigram
                }
            }
        }

        // Layer 4: User-learned frequencies
        let totalUserFreq = max(1, userFrequencies.values.reduce(0, +))
        for (word, freq) in userFrequencies {
            if !lowerPrefix.isEmpty && !word.hasPrefix(lowerPrefix) { continue }
            let prob = Double(freq) / Double(totalUserFreq)
            candidateScores[word, default: 0] += prob * userWeight
            if freq >= 3 {
                candidateSources[word] = .userLearned
            }
        }

        // Layer 5: Recency boost (exponential decay, half-life = 60s)
        let now = Date()
        let halfLife: TimeInterval = 60
        for entry in recentWords {
            let word = entry.word.lowercased()
            if !lowerPrefix.isEmpty && !word.hasPrefix(lowerPrefix) { continue }
            let age = now.timeIntervalSince(entry.timestamp)
            let decay = exp(-0.693 * age / halfLife)
            candidateScores[word, default: 0] += decay * recencyWeight
        }

        // Layer 6: Contextual boosting
        applyContextBoost(to: &candidateScores, context: contextType, prefix: lowerPrefix)

        // Layer 7: Diacritics boost — prefer the diacritical form
        if !lowerPrefix.isEmpty {
            if let diacritical = diacriticsMap[lowerPrefix] {
                candidateScores[diacritical, default: 0] += 0.05
                candidateSources[diacritical] = .contextual
            }
            // Also check if any candidate has a diacritical variant
            for key in Array(candidateScores.keys) {
                if let diacritical = diacriticsMap[key], diacritical != key {
                    let boost = candidateScores[key] ?? 0
                    candidateScores[diacritical, default: 0] += boost * 0.5
                    candidateSources[diacritical] = .contextual
                }
            }
        }

        // Exact prefix match gets a bonus
        if !lowerPrefix.isEmpty {
            for key in candidateScores.keys {
                if key == lowerPrefix {
                    candidateScores[key]! *= 1.3
                }
            }
        }

        let candidates = candidateScores.map { word, score in
            ScoredCandidate(
                word: word,
                score: score,
                source: candidateSources[word] ?? .unigram
            )
        }
        .sorted(by: >)
        .prefix(limit)

        return Array(candidates)
    }

    // MARK: - Learning

    /// Record a word the user typed to improve future predictions.
    func learn(word: String, previousWords: [String] = []) {
        guard SharedDefaults.learnFromTyping else { return }

        let lower = word.lowercased()
        guard lower.count >= 2 else { return }

        userFrequencies[lower, default: 0] += 1

        if let prev = previousWords.last?.lowercased() {
            var transitions = bigramProbs[prev] ?? []
            if let idx = transitions.firstIndex(where: { $0.0 == lower }) {
                let current = transitions[idx].1
                transitions[idx] = (lower, min(current + 0.01, 1.0))
            } else {
                transitions.append((lower, 0.05))
            }
            bigramProbs[prev] = transitions
        }

        if previousWords.count >= 2 {
            let prev1 = previousWords[previousWords.count - 1].lowercased()
            let prev2 = previousWords[previousWords.count - 2].lowercased()
            let key = "\(prev2)|\(prev1)"
            var transitions = trigramProbs[key] ?? []
            if let idx = transitions.firstIndex(where: { $0.0 == lower }) {
                let current = transitions[idx].1
                transitions[idx] = (lower, min(current + 0.02, 1.0))
            } else {
                transitions.append((lower, 0.08))
            }
            trigramProbs[key] = transitions
        }

        recentWords.append((word: lower, timestamp: Date()))
        if recentWords.count > maxRecentWords {
            recentWords.removeFirst(recentWords.count - maxRecentWords)
        }

        if userFrequencies.count % 20 == 0 {
            persistUserData()
        }
    }

    /// Check if a word exists in any model layer.
    func isKnownWord(_ word: String) -> Bool {
        let lower = word.lowercased()
        return unigramLogProbs[lower] != nil || userFrequencies[lower] != nil
    }

    /// Get the unigram probability of a word (0 if unknown).
    func wordProbability(_ word: String) -> Double {
        let lower = word.lowercased()
        if let logProb = unigramLogProbs[lower] {
            return exp(logProb)
        }
        if let freq = userFrequencies[lower] {
            let total = max(1, userFrequencies.values.reduce(0, +))
            return Double(freq) / Double(total) * 0.1
        }
        return 0
    }

    /// Get all known words starting with a prefix.
    func wordsWithPrefix(_ prefix: String, limit: Int = 50) -> [String] {
        let lower = prefix.lowercased()
        var results: [(String, Double)] = []

        for (word, logProb) in unigramLogProbs where word.hasPrefix(lower) {
            results.append((word, exp(logProb)))
        }
        for (word, freq) in userFrequencies where word.hasPrefix(lower) {
            if unigramLogProbs[word] == nil {
                results.append((word, Double(freq) * 0.001))
            }
        }

        results.sort { $0.1 > $1.1 }
        return Array(results.prefix(limit).map(\.0))
    }

    /// Find the diacritical variant of a word (for Romanian).
    func findDiacriticVariant(of word: String) -> String? {
        let lower = word.lowercased()
        return diacriticsMap[lower]
    }

    // MARK: - Context Detection

    enum InputContext {
        case general
        case email
        case url
        case code
        case messaging
        case search
    }

    private func applyContextBoost(
        to scores: inout [String: Double],
        context: InputContext,
        prefix: String
    ) {
        switch context {
        case .email:
            let emailWords = ["bună", "salut", "mulțumesc", "vă", "rog", "atașat",
                              "stimat", "domnule", "doamnă", "confirmare", "întâlnire",
                              "programare", "disponibil", "urgent", "răspuns"]
            for word in emailWords where word.hasPrefix(prefix) || prefix.isEmpty {
                scores[word, default: 0] *= 2.0
            }

        case .url:
            let urlParts = ["www", "com", "ro", "org", "net", "http", "https", "io"]
            for part in urlParts where part.hasPrefix(prefix) || prefix.isEmpty {
                scores[part, default: 0] *= 3.0
            }

        case .messaging:
            let casualWords = ["ok", "da", "nu", "hai", "mersi", "super", "cool",
                               "gata", "stai", "sigur", "mișto", "nasol", "haha",
                               "bine", "serios", "pa", "salut"]
            for word in casualWords where word.hasPrefix(prefix) || prefix.isEmpty {
                scores[word, default: 0] *= 1.8
            }

        case .code:
            let codeWords = ["func", "var", "let", "class", "struct", "enum", "return",
                             "import", "guard", "self", "nil", "true", "false", "print"]
            for word in codeWords where word.hasPrefix(prefix) || prefix.isEmpty {
                scores[word, default: 0] *= 2.5
            }

        case .search, .general:
            break
        }
    }

    // MARK: - Persistence

    func persistUserData() {
        if let data = try? JSONEncoder().encode(userFrequencies) {
            SharedDefaults.suite.set(data, forKey: SharedDefaults.Key.userBigramFrequencies.rawValue)
        }
    }

    private func loadUserData() {
        if let data = SharedDefaults.suite.data(forKey: SharedDefaults.Key.userBigramFrequencies.rawValue),
           let decoded = try? JSONDecoder().decode([String: Int].self, from: data) {
            userFrequencies = decoded
        }
    }

    // MARK: - Built-in Corpus (Romanian)

    /// Loads the Romanian language corpus from RomanianCorpus.
    private func loadBuiltInCorpus() {
        // Load Romanian unigram frequencies
        for (word, logProb) in RomanianCorpus.unigramFrequencies {
            unigramLogProbs[word] = logProb
        }

        // Load Romanian bigram transitions
        for (word, transitions) in RomanianCorpus.bigramTransitions {
            bigramProbs[word] = transitions
        }

        // Load Romanian trigram transitions
        for (key, transitions) in RomanianCorpus.trigramTransitions {
            trigramProbs[key] = transitions
        }

        // Load diacritics map
        diacriticsMap = RomanianCorpus.diacriticsMap
    }
}
