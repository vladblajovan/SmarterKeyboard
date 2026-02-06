import UIKit

// MARK: - Key Type

enum KeyType: Equatable {
    case character(String)
    case space
    case backspace
    case enter
    case shift
    case switchToNumbers
    case switchToLetters
    case switchToSymbols
    case globe
    case dismiss

    var displayText: String {
        switch self {
        case .character(let ch): return ch
        case .space: return "spațiu"
        case .backspace: return "⌫"
        case .enter: return "↵"
        case .shift: return "⇧"
        case .switchToNumbers: return "123"
        case .switchToLetters: return "ABC"
        case .switchToSymbols: return "#+="
        case .globe: return ""
        case .dismiss: return "⌨"
        }
    }

    var isSpecial: Bool {
        switch self {
        case .character: return false
        default: return true
        }
    }
}

// MARK: - Keyboard Button

/// A single key on the keyboard with appearance, haptic feedback, and tap handling.
final class KeyboardButton: UIButton {

    let keyType: KeyType
    private var isHighlighted_: Bool = false

    // MARK: - Appearance Constants

    private enum Appearance {
        static let cornerRadius: CGFloat = 5
        static let shadowOpacity: Float = 0.15
        static let shadowRadius: CGFloat = 0.5
        static let shadowOffset = CGSize(width: 0, height: 1)
        static let fontSize: CGFloat = 22
        static let specialFontSize: CGFloat = 15
        static let popupScale: CGFloat = 1.3
        static let popupOffset: CGFloat = -50
    }

    // MARK: - Initialization

    init(keyType: KeyType) {
        self.keyType = keyType
        super.init(frame: .zero)
        setupAppearance()
    }

    required init?(coder: NSCoder) {
        self.keyType = .character("")
        super.init(coder: coder)
    }

    // MARK: - Setup

    private func setupAppearance() {
        layer.cornerRadius = Appearance.cornerRadius
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = Appearance.shadowOpacity
        layer.shadowRadius = Appearance.shadowRadius
        layer.shadowOffset = Appearance.shadowOffset
        layer.masksToBounds = false

        if keyType == .globe {
            let config = UIImage.SymbolConfiguration(pointSize: Appearance.specialFontSize, weight: .medium)
            let image = UIImage(systemName: "globe", withConfiguration: config)
            setImage(image, for: .normal)
            tintColor = .label
        } else {
            setTitle(keyType.displayText, for: .normal)
            titleLabel?.adjustsFontSizeToFitWidth = true
            titleLabel?.minimumScaleFactor = 0.6

            if keyType.isSpecial {
                titleLabel?.font = .systemFont(ofSize: Appearance.specialFontSize, weight: .medium)
            } else {
                titleLabel?.font = .systemFont(ofSize: Appearance.fontSize, weight: .regular)
            }
        }

        updateColors(darkMode: false)
    }

    /// Update colors based on the current color scheme.
    func updateColors(darkMode: Bool) {
        if darkMode {
            if keyType.isSpecial {
                backgroundColor = UIColor(white: 0.37, alpha: 1)
            } else {
                backgroundColor = UIColor(white: 0.47, alpha: 1)
            }
            setTitleColor(.white, for: .normal)
            tintColor = .white
            layer.shadowColor = UIColor.black.cgColor
        } else {
            if keyType.isSpecial {
                backgroundColor = UIColor(red: 0.68, green: 0.70, blue: 0.73, alpha: 1)
            } else {
                backgroundColor = .white
            }
            setTitleColor(.black, for: .normal)
            tintColor = .black
            layer.shadowColor = UIColor(white: 0.3, alpha: 1).cgColor
        }
    }

    // MARK: - Touch Feedback

    override var isHighlighted: Bool {
        didSet {
            if isHighlighted && !isHighlighted_ {
                animatePress()
                isHighlighted_ = true
            } else if !isHighlighted && isHighlighted_ {
                animateRelease()
                isHighlighted_ = false
            }
        }
    }

    private func animatePress() {
        UIView.animate(withDuration: 0.05) {
            self.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
            self.alpha = 0.8
        }
    }

    private func animateRelease() {
        UIView.animate(withDuration: 0.1) {
            self.transform = .identity
            self.alpha = 1.0
        }
    }

    /// Show a character popup preview above the key (like native iOS keyboard).
    func showPopup() {
        guard case .character(let ch) = keyType else { return }

        let popup = UILabel()
        popup.text = ch
        popup.font = .systemFont(ofSize: 36, weight: .light)
        popup.textAlignment = .center
        popup.textColor = .black
        popup.backgroundColor = .white
        popup.layer.cornerRadius = 8
        popup.layer.masksToBounds = true
        popup.layer.shadowColor = UIColor.black.cgColor
        popup.layer.shadowOpacity = 0.2
        popup.layer.shadowRadius = 4
        popup.layer.shadowOffset = CGSize(width: 0, height: 2)
        popup.tag = 9999

        let popupSize = CGSize(width: bounds.width + 16, height: bounds.height + 20)
        popup.frame = CGRect(
            x: bounds.midX - popupSize.width / 2,
            y: -popupSize.height + 5,
            width: popupSize.width,
            height: popupSize.height
        )

        addSubview(popup)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            popup.removeFromSuperview()
        }
    }

    /// Remove any visible popup.
    func hidePopup() {
        viewWithTag(9999)?.removeFromSuperview()
    }
}
