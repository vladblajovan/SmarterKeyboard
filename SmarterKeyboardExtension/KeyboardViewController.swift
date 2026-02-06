import UIKit

// MARK: - Keyboard View Controller

/// The main view controller for the SmarterKeyboard extension.
/// Manages the keyboard lifecycle, input handling, and AI-powered suggestions.
final class KeyboardViewController: UIInputViewController {

    // MARK: - Properties

    private let keyboardView = KeyboardView()
    private let suggestionBar = SuggestionBar()
    private let predictionEngine = PredictionEngine()

    private var currentMode: KeyboardMode = .letters
    private var isShifted = false
    private var isCapsLocked = false
    private var showingDiacritics = false

    /// Tracks the current word being typed for prediction/correction.
    private var currentWordBuffer = ""

    /// Debounce timer for prediction updates.
    private var predictionTimer: Timer?

    /// Height constraint for the keyboard extension.
    private var heightConstraint: NSLayoutConstraint?

    // Auto-capitalization state
    private var shouldAutoCapitalize = true

    // Double-space-to-period
    private var lastSpaceTimestamp: Date?

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        setupUI()
        setupConstraints()
        configureKeyboard()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        updateAppearance()
        updateShiftState()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        updateSuggestions()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        predictionEngine.save()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        updateAppearance()
        updateShiftState()
    }

    // MARK: - UI Setup

    private func setupUI() {
        // Suggestion bar
        suggestionBar.delegate = self
        suggestionBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(suggestionBar)

        // Keyboard view
        keyboardView.delegate = self
        keyboardView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(keyboardView)
    }

    private func setupConstraints() {
        let totalHeight: CGFloat = 260

        heightConstraint = view.heightAnchor.constraint(equalToConstant: totalHeight)
        heightConstraint?.priority = .defaultHigh
        heightConstraint?.isActive = true

        NSLayoutConstraint.activate([
            // Suggestion bar at top
            suggestionBar.topAnchor.constraint(equalTo: view.topAnchor),
            suggestionBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            suggestionBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            suggestionBar.heightAnchor.constraint(equalToConstant: 44),

            // Keyboard below suggestion bar
            keyboardView.topAnchor.constraint(equalTo: suggestionBar.bottomAnchor),
            keyboardView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboardView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboardView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func configureKeyboard() {
        let isDark = isDarkMode()
        let rows = KeyboardLayout.rows(for: currentMode, shifted: isShifted || isCapsLocked)
        keyboardView.configure(with: rows, isDarkMode: isDark)
    }

    // MARK: - Appearance

    private func isDarkMode() -> Bool {
        textDocumentProxy.keyboardAppearance == .dark || traitCollection.userInterfaceStyle == .dark
    }

    private func updateAppearance() {
        let isDark = isDarkMode()
        view.backgroundColor = isDark
            ? UIColor(white: 0.18, alpha: 1.0)
            : UIColor(red: 0.82, green: 0.84, blue: 0.86, alpha: 1.0)
        keyboardView.updateTheme(isDarkMode: isDark)
        suggestionBar.updateColors(darkMode: isDark)
    }

    // MARK: - Shift / Caps Lock

    private func updateShiftState() {
        // Auto-capitalize at start of sentence or text field
        let proxy = textDocumentProxy
        if let before = proxy.documentContextBeforeInput {
            let trimmed = before.trimmingCharacters(in: .whitespaces)
            shouldAutoCapitalize = trimmed.isEmpty ||
                trimmed.hasSuffix(".") ||
                trimmed.hasSuffix("!") ||
                trimmed.hasSuffix("?") ||
                trimmed.hasSuffix("\n")
        } else {
            shouldAutoCapitalize = true
        }

        if shouldAutoCapitalize && !isCapsLocked {
            isShifted = true
            configureKeyboard()
        }
    }

    private func toggleShift() {
        if isCapsLocked {
            isCapsLocked = false
            isShifted = false
        } else if isShifted {
            // Double-tap shift -> caps lock
            isCapsLocked = true
        } else {
            isShifted = true
        }
        configureKeyboard()
    }

    // MARK: - Input Handling

    private func handleCharacterInput(_ character: String) {
        let proxy = textDocumentProxy

        // Double-space to period
        if character == " " {
            // Not a character key but handled via space key type; see handleKeyTap
        }

        proxy.insertText(character)

        // Track the current word
        if character == " " || character == "\n" {
            commitCurrentWord()
        } else if character.first?.isPunctuation == true && character != "'" && character != "-" {
            commitCurrentWord()
        } else {
            currentWordBuffer.append(character)
        }

        // Auto-unshift after character input (unless caps locked)
        if !isCapsLocked && isShifted && !character.first!.isPunctuation {
            isShifted = false
            configureKeyboard()
        }

        // Debounced suggestion update
        scheduleSuggestionUpdate()
    }

    private func handleBackspace() {
        let proxy = textDocumentProxy

        // Remove from current word buffer
        if !currentWordBuffer.isEmpty {
            currentWordBuffer.removeLast()
        }

        proxy.deleteBackward()
        scheduleSuggestionUpdate()
    }

    private func handleWordDelete() {
        let proxy = textDocumentProxy

        // Delete the previous word
        if let before = proxy.documentContextBeforeInput {
            let trimmed = before.trimmingCharacters(in: .whitespaces)
            if let lastSpace = trimmed.lastIndex(of: " ") {
                let charsToDelete = trimmed.distance(from: lastSpace, to: trimmed.endIndex)
                for _ in 0..<(charsToDelete + 1) { // +1 for the space
                    proxy.deleteBackward()
                }
            } else {
                // Delete everything
                for _ in 0..<before.count {
                    proxy.deleteBackward()
                }
            }
        }

        currentWordBuffer = ""
        scheduleSuggestionUpdate()
    }

    private func handleSpace() {
        let proxy = textDocumentProxy

        // Double-space to period
        let now = Date()
        if let lastSpace = lastSpaceTimestamp, now.timeIntervalSince(lastSpace) < 0.3 {
            // Replace the space with ". "
            proxy.deleteBackward()
            proxy.insertText(". ")
            commitCurrentWord()
            lastSpaceTimestamp = nil
            updateShiftState()
            scheduleSuggestionUpdate()
            return
        }
        lastSpaceTimestamp = now

        // Auto-correct before inserting space
        if !currentWordBuffer.isEmpty {
            let result = predictionEngine.autocorrectEngine.correct(
                word: currentWordBuffer,
                previousWords: recentWords(),
                contextType: predictionEngine.currentContext
            )

            if result.shouldAutoApply && result.corrected != currentWordBuffer {
                // Replace the typed word with the correction
                for _ in 0..<currentWordBuffer.count {
                    proxy.deleteBackward()
                }
                proxy.insertText(result.corrected)
                currentWordBuffer = result.corrected
            }
        }

        proxy.insertText(" ")
        commitCurrentWord()
        updateShiftState()
        scheduleSuggestionUpdate()
    }

    private func handleEnter() {
        let proxy = textDocumentProxy
        commitCurrentWord()
        proxy.insertText("\n")
        updateShiftState()
        scheduleSuggestionUpdate()
    }

    private func handleDiacritics() {
        showingDiacritics.toggle()

        if showingDiacritics {
            // Show diacritics row instead of first letter row
            let isDark = isDarkMode()
            var rows = KeyboardLayout.rows(for: .letters, shifted: isShifted || isCapsLocked)
            let diacRow = (isShifted || isCapsLocked)
                ? KeyboardLayout.diacriticsRowUpper
                : KeyboardLayout.diacriticsRow
            // Replace the first row with diacritics
            if !rows.isEmpty {
                rows[0] = diacRow
            }
            keyboardView.configure(with: rows, isDarkMode: isDark)
        } else {
            configureKeyboard()
        }
    }

    // MARK: - Word Management

    private func commitCurrentWord() {
        guard !currentWordBuffer.isEmpty else { return }
        predictionEngine.wordCommitted(currentWordBuffer)
        currentWordBuffer = ""
        showingDiacritics = false
    }

    /// Get recent words from the text proxy for context.
    private func recentWords() -> [String] {
        guard let before = textDocumentProxy.documentContextBeforeInput else { return [] }
        return before
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .suffix(2)
            .map(String.init)
    }

    // MARK: - Suggestions

    private func scheduleSuggestionUpdate() {
        predictionTimer?.invalidate()
        predictionTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: false) { [weak self] _ in
            self?.updateSuggestions()
        }
    }

    private func updateSuggestions() {
        guard SharedDefaults.predictionsEnabled else {
            suggestionBar.clear()
            return
        }

        let beforeCursor = textDocumentProxy.documentContextBeforeInput ?? ""
        let suggestions = predictionEngine.suggest(
            currentWord: currentWordBuffer,
            beforeCursor: beforeCursor
        )

        suggestionBar.updateSuggestions(suggestions.predictions)
    }

    /// Apply a suggestion from the suggestion bar.
    private func applySuggestion(_ suggestion: String) {
        let proxy = textDocumentProxy

        // Delete the current partial word
        for _ in 0..<currentWordBuffer.count {
            proxy.deleteBackward()
        }

        // Insert the suggestion + space
        proxy.insertText(suggestion + " ")

        // Learn from the selection
        let previousWords = recentWords()
        predictionEngine.wordCommitted(suggestion)
        currentWordBuffer = ""

        updateShiftState()
        scheduleSuggestionUpdate()
    }
}

// MARK: - KeyboardViewDelegate

extension KeyboardViewController: KeyboardViewDelegate {

    func keyboardView(_ view: KeyboardView, didTapKey keyType: KeyType) {
        switch keyType {
        case .character(let ch):
            handleCharacterInput(ch)

        case .space:
            handleSpace()

        case .backspace:
            handleBackspace()

        case .enter:
            handleEnter()

        case .shift:
            toggleShift()

        case .switchToNumbers:
            currentMode = .numbers
            showingDiacritics = false
            configureKeyboard()

        case .switchToLetters:
            currentMode = .letters
            showingDiacritics = false
            configureKeyboard()

        case .switchToSymbols:
            currentMode = .symbols
            showingDiacritics = false
            configureKeyboard()

        case .globe:
            advanceToNextInputMode()

        case .diacritics:
            handleDiacritics()

        case .dismiss:
            dismissKeyboard()
        }
    }

    func keyboardView(_ view: KeyboardView, didLongPressKey keyType: KeyType) {
        // Long press handling is done in KeyboardView via gesture recognizers
    }

    func keyboardView(_ view: KeyboardView, didSwipeBackspace wordDeleted: Bool) {
        if wordDeleted {
            handleWordDelete()
        } else {
            handleBackspace()
        }
    }
}

// MARK: - SuggestionBarDelegate

extension KeyboardViewController: SuggestionBarDelegate {

    func suggestionBar(_ bar: SuggestionBar, didSelectSuggestion suggestion: String) {
        applySuggestion(suggestion)
    }
}
