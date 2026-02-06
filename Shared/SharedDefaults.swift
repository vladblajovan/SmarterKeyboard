import Foundation

/// Shared constants and UserDefaults access between the main app and keyboard extension.
/// Uses an App Group container so both targets can read/write the same data.
enum SharedDefaults {
    static let suiteName = "group.com.smarterkeyboard.shared"

    static var suite: UserDefaults {
        UserDefaults(suiteName: suiteName) ?? .standard
    }

    // MARK: - Keys

    enum Key: String {
        case autocorrectEnabled
        case predictionsEnabled
        case hapticFeedbackEnabled
        case soundEnabled
        case learnFromTyping
        case personalDictionaryData
        case trigramModelData
        case userBigramFrequencies
        case typingHistory
        case theme
    }

    // MARK: - Accessors

    static var autocorrectEnabled: Bool {
        get { suite.object(forKey: Key.autocorrectEnabled.rawValue) as? Bool ?? true }
        set { suite.set(newValue, forKey: Key.autocorrectEnabled.rawValue) }
    }

    static var predictionsEnabled: Bool {
        get { suite.object(forKey: Key.predictionsEnabled.rawValue) as? Bool ?? true }
        set { suite.set(newValue, forKey: Key.predictionsEnabled.rawValue) }
    }

    static var hapticFeedbackEnabled: Bool {
        get { suite.object(forKey: Key.hapticFeedbackEnabled.rawValue) as? Bool ?? true }
        set { suite.set(newValue, forKey: Key.hapticFeedbackEnabled.rawValue) }
    }

    static var soundEnabled: Bool {
        get { suite.object(forKey: Key.soundEnabled.rawValue) as? Bool ?? true }
        set { suite.set(newValue, forKey: Key.soundEnabled.rawValue) }
    }

    static var learnFromTyping: Bool {
        get { suite.object(forKey: Key.learnFromTyping.rawValue) as? Bool ?? true }
        set { suite.set(newValue, forKey: Key.learnFromTyping.rawValue) }
    }

    static var theme: String {
        get { suite.string(forKey: Key.theme.rawValue) ?? "system" }
        set { suite.set(newValue, forKey: Key.theme.rawValue) }
    }
}
