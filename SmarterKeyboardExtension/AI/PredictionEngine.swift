import Foundation

// MARK: - Prediction Engine

/// Orchestrates the language model and autocorrect engine to provide
/// unified predictions, corrections, and next-word suggestions.
///
/// This is the single entry point the keyboard UI calls for all AI features.
final class PredictionEngine {

    let languageModel: LanguageModel
    let autocorrectEngine: AutocorrectEngine

    /// The last few words typed (sliding window for context).
    private var contextWindow: [String] = []
    private let maxContextSize = 10

    /// Detected input context for domain-specific boosting.
    private(set) var currentContext: LanguageModel.InputContext = .general

    init() {
        self.languageModel = LanguageModel()
        self.autocorrectEngine = AutocorrectEngine(languageModel: languageModel)
    }

    // MARK: - Unified Suggestion API

    struct SuggestionSet {
        /// The top autocorrect suggestion (if the current word appears misspelled).
        let correction: AutocorrectResult?

        /// Up to 3 word completions/predictions for the suggestion bar.
        let predictions: [String]

        /// Whether the correction should be auto-applied on space.
        var shouldAutocorrect: Bool {
            correction?.shouldAutoApply == true
        }
    }

    /// Generate suggestions for the current typing state.
    /// - Parameters:
    ///   - currentWord: The word fragment currently being typed
    ///   - beforeCursor: Full text before the cursor (for context extraction)
    func suggest(currentWord: String, beforeCursor: String) -> SuggestionSet {
        updateContext(from: beforeCursor)
        let previousWords = extractPreviousWords(from: beforeCursor, excluding: currentWord)

        // If no current word, provide next-word predictions
        if currentWord.isEmpty {
            let predictions = languageModel.predict(
                prefix: "",
                previousWords: previousWords,
                limit: 3,
                contextType: currentContext
            ).map(\.word)
            return SuggestionSet(correction: nil, predictions: predictions)
        }

        // Get autocorrect result
        let correction = autocorrectEngine.correct(
            word: currentWord,
            previousWords: previousWords,
            contextType: currentContext
        )

        // Get predictions (word completions)
        var predictions = languageModel.predict(
            prefix: currentWord,
            previousWords: previousWords,
            limit: 5,
            contextType: currentContext
        ).map(\.word)

        // If we have a good correction, put it first
        if correction.correctionType != .none && correction.confidence > 0.5 {
            predictions.removeAll { $0 == correction.corrected.lowercased() }
            predictions.insert(correction.corrected.lowercased(), at: 0)
        }

        // Always include the exact typed word as an option (user may mean it)
        let lowerCurrent = currentWord.lowercased()
        predictions.removeAll { $0 == lowerCurrent }
        if !predictions.isEmpty {
            // Put what the user typed as the second option
            predictions.insert(lowerCurrent, at: min(1, predictions.count))
        }

        // Trim to 3
        predictions = Array(predictions.prefix(3))

        // Apply proper casing
        predictions = predictions.map { word in
            if currentWord.first?.isUppercase == true {
                return word.prefix(1).uppercased() + word.dropFirst()
            }
            return word
        }

        let finalCorrection = correction.correctionType != .none ? correction : nil
        return SuggestionSet(correction: finalCorrection, predictions: predictions)
    }

    // MARK: - Word Committed

    /// Called when a word is committed (space pressed, suggestion tapped).
    /// Updates context and triggers learning.
    func wordCommitted(_ word: String) {
        contextWindow.append(word)
        if contextWindow.count > maxContextSize {
            contextWindow.removeFirst()
        }

        // Learn the word and its context
        let previousWords = Array(contextWindow.dropLast().suffix(2))
        languageModel.learn(word: word, previousWords: previousWords)
    }

    /// Called when the user starts a new text field / conversation.
    func resetContext() {
        contextWindow.removeAll()
        currentContext = .general
    }

    // MARK: - Context Detection

    /// Analyze the text to detect the input domain.
    private func updateContext(from text: String) {
        let lower = text.lowercased()

        if lower.contains("@") && (lower.contains("subject") || lower.contains("dear") || lower.contains("hi ")) {
            currentContext = .email
        } else if lower.contains("http") || lower.contains("www.") || lower.contains(".com") {
            currentContext = .url
        } else if lower.contains("func ") || lower.contains("var ") || lower.contains("let ") ||
                    lower.contains("class ") || lower.contains("{") || lower.contains("}") {
            currentContext = .code
        } else if text.count < 100 && (lower.contains("lol") || lower.contains("haha") ||
                    lower.contains("omg") || lower.contains("😀")) {
            currentContext = .messaging
        } else {
            currentContext = .general
        }
    }

    /// Extract previous words from the text buffer.
    private func extractPreviousWords(from text: String, excluding current: String) -> [String] {
        var words = text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }

        // Remove the current partial word
        if let last = words.last, last.lowercased().hasPrefix(current.lowercased()) {
            words.removeLast()
        }

        return Array(words.suffix(2))
    }

    // MARK: - Diacritics Suggestions (Romanian)

    /// Suggest diacritical variants for Romanian text.
    func suggestDiacritics(for word: String) -> String? {
        let diacriticMap: [String: String] = [
            "a": "ă", "A": "Ă",
            "i": "î", "I": "Î",
            "s": "ș", "S": "Ș",
            "t": "ț", "T": "Ț",
        ]

        // Check if the word without diacritics matches a known Romanian word with diacritics
        let withDiacritics = languageModel.findDiacriticVariant(of: word)
        if let variant = withDiacritics, variant != word {
            return variant
        }

        return nil
    }

    // MARK: - Persistence

    func save() {
        languageModel.persistUserData()
    }
}
