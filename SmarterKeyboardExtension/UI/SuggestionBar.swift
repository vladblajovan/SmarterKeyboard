import UIKit

// MARK: - Suggestion Bar Delegate

protocol SuggestionBarDelegate: AnyObject {
    func suggestionBar(_ bar: SuggestionBar, didSelectSuggestion suggestion: String)
}

// MARK: - Suggestion Bar

/// The prediction/suggestion strip displayed above the keyboard.
/// Shows up to 3 word suggestions with the middle one being the primary autocorrect candidate.
final class SuggestionBar: UIView {

    weak var delegate: SuggestionBarDelegate?

    private let stackView = UIStackView()
    private var suggestionButtons: [UIButton] = []
    private let separatorLeft = UIView()
    private let separatorRight = UIView()

    // MARK: - Appearance

    private enum Appearance {
        static let height: CGFloat = 44
        static let fontSize: CGFloat = 16
        static let separatorWidth: CGFloat = 0.5
        static let highlightColor = UIColor(red: 0.0, green: 0.48, blue: 1.0, alpha: 1.0)
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: Appearance.height)
    }

    // MARK: - Init

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        // Background
        backgroundColor = UIColor(white: 0.82, alpha: 1.0)

        // Stack view for 3 suggestion buttons
        stackView.axis = .horizontal
        stackView.distribution = .fillEqually
        stackView.alignment = .fill
        stackView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: topAnchor),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])

        // Create 3 suggestion slots
        for i in 0..<3 {
            let button = UIButton(type: .system)
            button.setTitle("", for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: Appearance.fontSize)
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.titleLabel?.minimumScaleFactor = 0.7
            button.setTitleColor(.black, for: .normal)
            button.tag = i
            button.addTarget(self, action: #selector(suggestionTapped(_:)), for: .touchUpInside)
            stackView.addArrangedSubview(button)
            suggestionButtons.append(button)
        }

        // Separators between suggestions
        addSeparator(separatorLeft, afterButtonIndex: 0)
        addSeparator(separatorRight, afterButtonIndex: 1)

        // Top border
        let topBorder = UIView()
        topBorder.backgroundColor = UIColor(white: 0.7, alpha: 1.0)
        topBorder.translatesAutoresizingMaskIntoConstraints = false
        addSubview(topBorder)
        NSLayoutConstraint.activate([
            topBorder.topAnchor.constraint(equalTo: topAnchor),
            topBorder.leadingAnchor.constraint(equalTo: leadingAnchor),
            topBorder.trailingAnchor.constraint(equalTo: trailingAnchor),
            topBorder.heightAnchor.constraint(equalToConstant: 0.5),
        ])
    }

    private func addSeparator(_ separator: UIView, afterButtonIndex index: Int) {
        guard index < suggestionButtons.count else { return }
        separator.backgroundColor = UIColor(white: 0.65, alpha: 1.0)
        separator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(separator)

        let button = suggestionButtons[index]
        NSLayoutConstraint.activate([
            separator.leadingAnchor.constraint(equalTo: button.trailingAnchor),
            separator.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            separator.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            separator.widthAnchor.constraint(equalToConstant: Appearance.separatorWidth),
        ])
    }

    // MARK: - Update Suggestions

    /// Update the displayed suggestions. The first suggestion is treated as the
    /// primary autocorrect candidate and displayed with emphasis.
    func updateSuggestions(_ suggestions: [String]) {
        for (i, button) in suggestionButtons.enumerated() {
            if i < suggestions.count {
                let text = suggestions[i]
                button.setTitle(text, for: .normal)
                button.isHidden = false

                // Highlight the primary suggestion (first = autocorrect candidate)
                if i == 0 && suggestions.count > 1 {
                    button.titleLabel?.font = .systemFont(ofSize: Appearance.fontSize, weight: .semibold)
                    button.setTitleColor(Appearance.highlightColor, for: .normal)
                } else {
                    button.titleLabel?.font = .systemFont(ofSize: Appearance.fontSize, weight: .regular)
                    button.setTitleColor(.black, for: .normal)
                }
            } else {
                button.setTitle("", for: .normal)
                button.isHidden = suggestions.isEmpty
            }
        }

        separatorLeft.isHidden = suggestions.count < 2
        separatorRight.isHidden = suggestions.count < 3
    }

    /// Clear all suggestions.
    func clear() {
        updateSuggestions([])
    }

    // MARK: - Actions

    @objc private func suggestionTapped(_ sender: UIButton) {
        guard let title = sender.title(for: .normal), !title.isEmpty else { return }

        // Brief highlight animation
        UIView.animate(withDuration: 0.08, animations: {
            sender.backgroundColor = UIColor(white: 0.72, alpha: 1.0)
        }) { _ in
            UIView.animate(withDuration: 0.08) {
                sender.backgroundColor = .clear
            }
        }

        delegate?.suggestionBar(self, didSelectSuggestion: title)
    }

    // MARK: - Theme

    func updateColors(darkMode: Bool) {
        if darkMode {
            backgroundColor = UIColor(white: 0.22, alpha: 1.0)
            for button in suggestionButtons {
                button.setTitleColor(.white, for: .normal)
            }
            separatorLeft.backgroundColor = UIColor(white: 0.4, alpha: 1.0)
            separatorRight.backgroundColor = UIColor(white: 0.4, alpha: 1.0)
        } else {
            backgroundColor = UIColor(white: 0.82, alpha: 1.0)
            for (i, button) in suggestionButtons.enumerated() {
                if i == 0 {
                    button.setTitleColor(Appearance.highlightColor, for: .normal)
                } else {
                    button.setTitleColor(.black, for: .normal)
                }
            }
            separatorLeft.backgroundColor = UIColor(white: 0.65, alpha: 1.0)
            separatorRight.backgroundColor = UIColor(white: 0.65, alpha: 1.0)
        }
    }
}
