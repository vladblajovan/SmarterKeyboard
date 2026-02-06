# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

AI-powered Romanian iOS keyboard with on-device autocorrect and predictions. No network calls — all AI runs locally using an N-gram language model.

## Build & Run

- Open `SmarterKeyboard.xcodeproj` in Xcode 15+
- **Two targets**: `SmarterKeyboard` (host app) and `SmarterKeyboardExtension` (keyboard extension)
- Both targets require the same signing team and the App Group `group.com.smarterkeyboard.shared`
- Build & Run on a **physical device** (keyboard extensions don't work in Simulator)
- After installing: Settings → General → Keyboard → Keyboards → Add → SmarterKeyboard
- Command-line build: `xcodebuild -project SmarterKeyboard.xcodeproj -scheme SmarterKeyboard -destination 'platform=iOS,name=<DEVICE>'`
- No SPM packages, CocoaPods, or external dependencies
- No test targets currently exist

## Architecture

### Two-target structure

- **SmarterKeyboard/** — SwiftUI host app with onboarding wizard and settings. Entry point: `SmarterKeyboardApp.swift`. Single view: `ContentView.swift` (contains `OnboardingView` and `SettingsView`).
- **SmarterKeyboardExtension/** — UIKit keyboard extension. Entry point: `KeyboardViewController.swift` (subclass of `UIInputViewController`).
- **Shared/** — `SharedDefaults.swift` — App Group UserDefaults wrapper shared by both targets. Both targets compile this file independently (not a framework).

### Keyboard Extension internals

**UI layer** (`SmarterKeyboardExtension/UI/`) — pure UIKit, no SwiftUI:
- `KeyboardView` — main grid arranging `KeyboardButton` instances in `UIStackView` rows. Delegates key taps/long-presses to `KeyboardViewController`.
- `KeyboardButton` — individual key with press animation and character popup preview.
- `KeyboardLayout` — static layout definitions for letters/numbers/symbols modes plus Romanian diacritics rows. Defines `KeyType` enum (in `KeyboardButton.swift`).
- `SuggestionBar` — 3-slot prediction strip above keyboard.

**AI layer** (`SmarterKeyboardExtension/AI/`) — the prediction pipeline:
- `PredictionEngine` — single entry point for all AI features. Orchestrates `LanguageModel` + `AutocorrectEngine`. Called from `KeyboardViewController` for suggestions and autocorrect-on-space.
- `LanguageModel` — 7-layer scoring: unigram, bigram, trigram, user-learned, recency (60s half-life), contextual domain boost, diacritics boost. Interpolation weights are hardcoded constants.
- `AutocorrectEngine` — multi-model correction: Damerau-Levenshtein edit distance, QWERTY proximity model, phonetic matching (Metaphone-inspired), common misspellings DB, doubled-character fix, context-aware ranking.
- `RomanianCorpus` — static data: ~600 word unigram frequencies, bigram/trigram transition tables, diacritics map (non-diacritical → proper form), common misspellings dictionary.

### Data flow

1. User taps key → `KeyboardView` → `KeyboardViewDelegate` → `KeyboardViewController`
2. `KeyboardViewController` manages `currentWordBuffer` and calls `PredictionEngine.suggest()` on a 50ms debounce timer
3. On space: `AutocorrectEngine.correct()` runs, may replace typed word, then `PredictionEngine.wordCommitted()` updates context and learns
4. Suggestion bar tap → `applySuggestion()` replaces current word + adds space

### Settings sync

Settings are stored in App Group UserDefaults (`SharedDefaults.suite`). The host app uses `@AppStorage` with the shared suite; the extension reads `SharedDefaults` static properties directly. Keys: `autocorrectEnabled`, `predictionsEnabled`, `hapticFeedbackEnabled`, `soundEnabled`, `learnFromTyping`.

## Key Conventions

- All UI strings are in Romanian (the app's primary language is Romanian)
- `developmentRegion` is `ro` in the project
- iOS deployment target: 16.0, Swift 5.9+
- Host app uses SwiftUI; keyboard extension uses UIKit exclusively
- The `KeyType` enum is defined in `KeyboardButton.swift`, not `KeyboardLayout.swift`
- User-learned data persists via JSON-encoded `[String: Int]` in `SharedDefaults.Key.userBigramFrequencies`
- The pbxproj uses manually-assigned IDs (A10001, A20001, etc.) — not Xcode-generated UUIDs
