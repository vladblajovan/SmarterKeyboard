import UIKit

// MARK: - Keyboard View Delegate

protocol KeyboardViewDelegate: AnyObject {
    func keyboardView(_ view: KeyboardView, didTapKey keyType: KeyType)
    func keyboardView(_ view: KeyboardView, didLongPressKey keyType: KeyType)
    func keyboardView(_ view: KeyboardView, didSwipeBackspace wordDeleted: Bool)
}

// MARK: - Keyboard View

/// The main keyboard grid view that arranges keys in rows.
/// Handles layout, theming, and touch event forwarding.
final class KeyboardView: UIView {

    weak var delegate: KeyboardViewDelegate?

    private var rows: [UIStackView] = []
    private var allButtons: [KeyboardButton] = []
    private let containerStack = UIStackView()

    // Backspace continuous delete
    private var backspaceTimer: Timer?
    private var backspaceAcceleration: TimeInterval = 0.12
    private var backspaceCount = 0

    // Long press for diacritics
    private var diacriticsPopup: DiacriticsPopupView?

    // Haptic feedback (pre-allocated for responsiveness)
    private let keyImpact = UIImpactFeedbackGenerator(style: .rigid)

    // MARK: - Layout Constants

    private enum Layout {
        static let rowSpacing: CGFloat = 8
        static let keySpacing: CGFloat = 5
        static let verticalPadding: CGFloat = 4
        static let horizontalPadding: CGFloat = 3
        static let keyHeight: CGFloat = 42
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
        keyImpact.prepare()
        containerStack.axis = .vertical
        containerStack.spacing = Layout.rowSpacing
        containerStack.alignment = .fill
        containerStack.distribution = .fillEqually
        containerStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(containerStack)

        NSLayoutConstraint.activate([
            containerStack.topAnchor.constraint(equalTo: topAnchor, constant: Layout.verticalPadding),
            containerStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Layout.verticalPadding),
            containerStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Layout.horizontalPadding),
            containerStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Layout.horizontalPadding),
        ])
    }

    // MARK: - Configuration

    /// Set up the keyboard with the given key layout.
    func configure(with keyRows: [[KeyType]], isDarkMode: Bool) {
        // Clear existing
        for row in rows { row.removeFromSuperview() }
        rows.removeAll()
        allButtons.removeAll()

        for keyRow in keyRows {
            let rowStack = UIStackView()
            rowStack.axis = .horizontal
            rowStack.spacing = Layout.keySpacing
            rowStack.alignment = .fill
            rowStack.distribution = .fill

            var rowRefCharButton: KeyboardButton?
            var deferredSpecialButtons: [(KeyboardButton, CGFloat)] = []

            for keyType in keyRow {
                let button = KeyboardButton(keyType: keyType)
                button.updateColors(darkMode: isDarkMode)
                button.translatesAutoresizingMaskIntoConstraints = false

                // Add tap handler
                button.addTarget(self, action: #selector(keyTapped(_:)), for: .touchUpInside)

                // Long press for backspace continuous delete
                if keyType == .backspace {
                    let longPress = UILongPressGestureRecognizer(target: self, action: #selector(backspaceLongPress(_:)))
                    longPress.minimumPressDuration = 0.3
                    button.addGestureRecognizer(longPress)
                }

                // Long press for diacritics on applicable keys
                if case .character(let ch) = keyType,
                   let char = ch.first,
                   KeyboardLayout.romanianDiacritics[char] != nil ||
                   KeyboardLayout.romanianDiacritics[Character(ch.lowercased())] != nil {
                    let longPress = UILongPressGestureRecognizer(target: self, action: #selector(diacriticLongPress(_:)))
                    longPress.minimumPressDuration = 0.3
                    button.addGestureRecognizer(longPress)
                }

                rowStack.addArrangedSubview(button)
                allButtons.append(button)

                // Width constraints (within-row only to avoid cross-row conflicts)
                if case .character = keyType {
                    if let ref = rowRefCharButton {
                        button.widthAnchor.constraint(equalTo: ref.widthAnchor).isActive = true
                    } else {
                        rowRefCharButton = button
                    }
                    // Char keys allow stretching to fill (lower hugging than special keys)
                    button.setContentHuggingPriority(.defaultLow, for: .horizontal)
                } else if keyType == .space {
                    button.setContentHuggingPriority(.defaultLow - 100, for: .horizontal)
                    button.setContentCompressionResistancePriority(.defaultLow - 100, for: .horizontal)
                } else {
                    // Special keys: minimum width + resist stretching
                    let normalKeyWidth: CGFloat = 32
                    let multiplier = KeyboardLayout.widthMultiplier(for: keyType)
                    button.widthAnchor.constraint(greaterThanOrEqualToConstant: normalKeyWidth * multiplier).isActive = true
                    button.setContentHuggingPriority(.defaultHigh, for: .horizontal)
                    // Defer proportional constraint until we have a char reference
                    if rowRefCharButton == nil {
                        deferredSpecialButtons.append((button, multiplier))
                    } else {
                        let c = button.widthAnchor.constraint(equalTo: rowRefCharButton!.widthAnchor, multiplier: multiplier)
                        c.priority = .defaultHigh
                        c.isActive = true
                    }
                }
            }

            // Apply deferred proportional constraints for special keys that appeared before any char key
            if let ref = rowRefCharButton {
                for (button, multiplier) in deferredSpecialButtons {
                    let c = button.widthAnchor.constraint(equalTo: ref.widthAnchor, multiplier: multiplier)
                    c.priority = .defaultHigh
                    c.isActive = true
                }
            }

            containerStack.addArrangedSubview(rowStack)
            rows.append(rowStack)
        }
    }

    // MARK: - Theme

    func updateTheme(isDarkMode: Bool) {
        for button in allButtons {
            button.updateColors(darkMode: isDarkMode)
        }
    }

    // MARK: - Actions

    @objc private func keyTapped(_ sender: KeyboardButton) {
        // Show popup for character keys
        if case .character = sender.keyType {
            sender.showPopup()
        }

        // Haptic feedback (pre-prepared rigid style mimics native keyboard click)
        if SharedDefaults.hapticFeedbackEnabled {
            keyImpact.impactOccurred(intensity: 0.5)
            keyImpact.prepare()
        }

        delegate?.keyboardView(self, didTapKey: sender.keyType)
    }

    @objc private func backspaceLongPress(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            backspaceCount = 0
            backspaceAcceleration = 0.12
            startContinuousBackspace()
        case .ended, .cancelled:
            stopContinuousBackspace()
        default:
            break
        }
    }

    private func startContinuousBackspace() {
        backspaceTimer?.invalidate()
        backspaceTimer = Timer.scheduledTimer(withTimeInterval: backspaceAcceleration, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.backspaceCount += 1

            // After 10 chars, start deleting whole words
            if self.backspaceCount > 10 {
                self.delegate?.keyboardView(self, didSwipeBackspace: true)
            } else {
                self.delegate?.keyboardView(self, didTapKey: .backspace)
            }

            // Accelerate
            if self.backspaceCount > 5 {
                self.backspaceAcceleration = max(0.03, self.backspaceAcceleration * 0.85)
                self.backspaceTimer?.invalidate()
                self.startContinuousBackspace()
            }
        }
    }

    private func stopContinuousBackspace() {
        backspaceTimer?.invalidate()
        backspaceTimer = nil
    }

    // MARK: - Diacritics Long Press

    @objc private func diacriticLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard let button = gesture.view as? KeyboardButton,
              case .character(let ch) = button.keyType,
              let char = ch.first else { return }

        let lookupChar = Character(ch.lowercased())
        guard let variants = KeyboardLayout.romanianDiacritics[lookupChar] ??
                KeyboardLayout.romanianDiacritics[char] else { return }

        // Apply case if needed
        let isUpper = char.isUppercase
        let displayVariants = isUpper ? variants.map { $0.uppercased() } : variants

        switch gesture.state {
        case .began:
            showDiacriticsPopup(above: button, variants: displayVariants)
        case .changed:
            diacriticsPopup?.updateSelection(at: gesture.location(in: diacriticsPopup))
        case .ended:
            if let selected = diacriticsPopup?.selectedVariant {
                delegate?.keyboardView(self, didTapKey: .character(selected))
            }
            dismissDiacriticsPopup()
        case .cancelled:
            dismissDiacriticsPopup()
        default:
            break
        }
    }

    private func showDiacriticsPopup(above button: UIButton, variants: [String]) {
        let popup = DiacriticsPopupView(variants: variants)
        popup.translatesAutoresizingMaskIntoConstraints = false
        addSubview(popup)

        let buttonFrame = button.convert(button.bounds, to: self)
        let popupWidth = CGFloat(variants.count) * 44 + 16
        let popupHeight: CGFloat = 50

        NSLayoutConstraint.activate([
            popup.centerXAnchor.constraint(equalTo: leadingAnchor, constant: buttonFrame.midX),
            popup.bottomAnchor.constraint(equalTo: topAnchor, constant: buttonFrame.minY - 4),
            popup.widthAnchor.constraint(equalToConstant: popupWidth),
            popup.heightAnchor.constraint(equalToConstant: popupHeight),
        ])

        diacriticsPopup = popup
    }

    private func dismissDiacriticsPopup() {
        diacriticsPopup?.removeFromSuperview()
        diacriticsPopup = nil
    }
}

// MARK: - Diacritics Popup View

/// Popup view that shows Romanian diacritical variants when long-pressing a key.
final class DiacriticsPopupView: UIView {

    private let variants: [String]
    private var buttons: [UIButton] = []
    private(set) var selectedVariant: String?

    init(variants: [String]) {
        self.variants = variants
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        self.variants = []
        super.init(coder: coder)
    }

    private func setup() {
        backgroundColor = .white
        layer.cornerRadius = 8
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 4
        layer.shadowOffset = CGSize(width: 0, height: 2)

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
        ])

        for variant in variants {
            let btn = UIButton(type: .system)
            btn.setTitle(variant, for: .normal)
            btn.titleLabel?.font = .systemFont(ofSize: 22)
            btn.setTitleColor(.black, for: .normal)
            btn.backgroundColor = .clear
            btn.layer.cornerRadius = 4
            stack.addArrangedSubview(btn)
            buttons.append(btn)
        }
    }

    func updateSelection(at point: CGPoint) {
        selectedVariant = nil
        for (i, button) in buttons.enumerated() {
            let frame = button.convert(button.bounds, to: self)
            if frame.contains(point) {
                selectedVariant = variants[i]
                button.backgroundColor = UIColor(red: 0.0, green: 0.48, blue: 1.0, alpha: 0.3)
            } else {
                button.backgroundColor = .clear
            }
        }
    }
}
