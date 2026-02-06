import UIKit

// MARK: - Keyboard Mode

enum KeyboardMode {
    case letters
    case numbers
    case symbols
}

// MARK: - Keyboard Layout

/// Manages the key layout for different keyboard modes (letters, numbers, symbols).
/// Supports Romanian QWERTY layout with dedicated diacritics handling.
struct KeyboardLayout {

    // MARK: - Romanian QWERTY Layout

    /// Standard letter rows for Romanian QWERTY.
    static let letterRows: [[KeyType]] = [
        // Row 1
        [.character("q"), .character("w"), .character("e"), .character("r"), .character("t"),
         .character("y"), .character("u"), .character("i"), .character("o"), .character("p")],
        // Row 2
        [.character("a"), .character("s"), .character("d"), .character("f"), .character("g"),
         .character("h"), .character("j"), .character("k"), .character("l")],
        // Row 3 (with shift and backspace)
        [.shift, .character("z"), .character("x"), .character("c"), .character("v"),
         .character("b"), .character("n"), .character("m"), .backspace],
        // Row 4 (bottom row)
        [.switchToNumbers, .globe, .diacritics, .space, .character("."), .enter]
    ]

    /// Uppercase letter rows.
    static let upperLetterRows: [[KeyType]] = [
        [.character("Q"), .character("W"), .character("E"), .character("R"), .character("T"),
         .character("Y"), .character("U"), .character("I"), .character("O"), .character("P")],
        [.character("A"), .character("S"), .character("D"), .character("F"), .character("G"),
         .character("H"), .character("J"), .character("K"), .character("L")],
        [.shift, .character("Z"), .character("X"), .character("C"), .character("V"),
         .character("B"), .character("N"), .character("M"), .backspace],
        [.switchToNumbers, .globe, .diacritics, .space, .character("."), .enter]
    ]

    /// Number and punctuation layout.
    static let numberRows: [[KeyType]] = [
        [.character("1"), .character("2"), .character("3"), .character("4"), .character("5"),
         .character("6"), .character("7"), .character("8"), .character("9"), .character("0")],
        [.character("-"), .character("/"), .character(":"), .character(";"), .character("("),
         .character(")"), .character("€"), .character("&"), .character("@")],
        [.switchToSymbols, .character("."), .character(","), .character("?"), .character("!"),
         .character("'"), .character("\""), .backspace],
        [.switchToLetters, .globe, .space, .character("."), .enter]
    ]

    /// Symbols layout.
    static let symbolRows: [[KeyType]] = [
        [.character("["), .character("]"), .character("{"), .character("}"), .character("#"),
         .character("%"), .character("^"), .character("*"), .character("+"), .character("=")],
        [.character("_"), .character("\\"), .character("|"), .character("~"), .character("<"),
         .character(">"), .character("$"), .character("£"), .character("¥")],
        [.switchToNumbers, .character("."), .character(","), .character("?"), .character("!"),
         .character("'"), .character("\""), .backspace],
        [.switchToLetters, .globe, .space, .character("."), .enter]
    ]

    // MARK: - Romanian Diacritics

    /// Map base characters to their Romanian diacritical variants.
    /// Long-press on these keys will show diacritical alternatives.
    static let romanianDiacritics: [Character: [String]] = [
        "a": ["ă", "â"],
        "A": ["Ă", "Â"],
        "i": ["î"],
        "I": ["Î"],
        "s": ["ș"],
        "S": ["Ș"],
        "t": ["ț"],
        "T": ["Ț"],
    ]

    /// Quick diacritics row (shown when diacritics key is tapped).
    static let diacriticsRow: [KeyType] = [
        .character("ă"), .character("â"), .character("î"),
        .character("ș"), .character("ț"),
    ]

    static let diacriticsRowUpper: [KeyType] = [
        .character("Ă"), .character("Â"), .character("Î"),
        .character("Ș"), .character("Ț"),
    ]

    // MARK: - Layout Selection

    static func rows(for mode: KeyboardMode, shifted: Bool) -> [[KeyType]] {
        switch mode {
        case .letters:
            return shifted ? upperLetterRows : letterRows
        case .numbers:
            return numberRows
        case .symbols:
            return symbolRows
        }
    }

    // MARK: - Key Sizing

    /// Relative width multiplier for special keys.
    static func widthMultiplier(for key: KeyType) -> CGFloat {
        switch key {
        case .space: return 4.0
        case .shift, .backspace: return 1.5
        case .switchToNumbers, .switchToLetters, .switchToSymbols: return 1.5
        case .enter: return 1.5
        case .diacritics: return 1.3
        case .globe: return 1.0
        case .dismiss: return 1.0
        case .character: return 1.0
        }
    }
}
