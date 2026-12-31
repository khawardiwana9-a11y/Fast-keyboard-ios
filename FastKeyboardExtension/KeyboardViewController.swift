import UIKit

// Fast Keyboard extension — iPhone dark keyboard jaisa design.
// Note: iOS keyboard kisi doosri app (Yalla Ludo) ka Send button
// nahi daba sakta - Apple ne ye rok rakha hai. Auto-Send ON ho to
// har letter ke baad newline insert hota hai; jin apps mein
// return = send hota hai wahan message khud chala jayega.

private final class KeyButton: UIButton {
    var normalColor: UIColor = UIColor(red: 0.28, green: 0.28, blue: 0.29, alpha: 1) // #48484a
    override var isHighlighted: Bool {
        didSet {
            backgroundColor = isHighlighted
                ? UIColor(red: 0.42, green: 0.42, blue: 0.44, alpha: 1)
                : normalColor
        }
    }
}

class KeyboardViewController: UIInputViewController {
    private let appGroupID = "group.com.khawar.fastkeyboard"
    private var defaults: UserDefaults {
        // App Group GBox signing mein strip ho sakta hai; fallback standard defaults
        UserDefaults(suiteName: appGroupID) ?? .standard
    }
    // Cached: har tap par UserDefaults parhna slow hai, is liye setting
    // sirf keyboard khulne par parhi jati hai, tap par nahi.
    private var autoSend = true
    private func loadAutoSend() {
        autoSend = defaults.object(forKey: "auto_send_enabled") == nil
            ? true : defaults.bool(forKey: "auto_send_enabled")
    }

    private enum Mode { case letters, digits, symbols }
    private var mode: Mode = .letters
    private var uppercase = true
    private var rootStack: UIStackView?
    private var globeButton: KeyButton?
    private var heightConstraint: NSLayoutConstraint?
    private var letterButtons: [(button: KeyButton, letter: String)] = []
    private var shiftButton: KeyButton?
    private var deleteTimer: Timer?

    // iPhone dark keyboard colors
    private let bgColor = UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1)      // #1c1c1e
    private let keyColor = UIColor(red: 0.28, green: 0.28, blue: 0.29, alpha: 1)     // #48484a
    private let funcColor = UIColor(red: 0.23, green: 0.23, blue: 0.24, alpha: 1)    // #3a3a3c
    private let keyHeight: CGFloat = 46

    override func viewDidLoad() {
        super.viewDidLoad()
        loadAutoSend()
        buildKeyboard()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadAutoSend()
        // Sirf pehli dafa build karo; har appear par rebuild karne se
        // extension flash karke band ho sakta hai (crash loop).
        if rootStack == nil { buildKeyboard() }
        globeButton?.isHidden = !needsInputModeSwitchKey
    }

    // MARK: - Key factory (touch-down = instant drop, zero delay)

    private func makeKey(title: String? = nil,
                         symbol: String? = nil,
                         fontSize: CGFloat = 24,
                         function: Bool = false,
                         action: @escaping () -> Void) -> KeyButton {
        let button = KeyButton(type: .custom)
        button.normalColor = function ? funcColor : keyColor
        button.backgroundColor = button.normalColor
        button.layer.cornerRadius = 7
        button.layer.masksToBounds = true
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: fontSize, weight: .regular)
        if let title { button.setTitle(title, for: .normal) }
        if let symbol {
            let cfg = UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)
            button.setImage(UIImage(systemName: symbol, withConfiguration: cfg), for: .normal)
            button.tintColor = .white
        }
        button.heightAnchor.constraint(equalToConstant: keyHeight).isActive = true
        // Ungli lagte hi action — touch-up ka wait nahi.
        button.addAction(UIAction { _ in action() }, for: .touchDown)
        return button
    }

    private func letterKey(_ letter: String) -> KeyButton {
        let b = makeKey(title: uppercase ? letter : letter.lowercased()) { [weak self] in
            guard let self else { return }
            self.insert(self.uppercase ? letter : letter.lowercased())
        }
        letterButtons.append((b, letter))
        return b
    }

    private func deleteKey() -> KeyButton {
        let b = makeKey(symbol: "delete.left", function: true) { [weak self] in
            self?.textDocumentProxy.deleteBackward()
        }
        // Hold karne par repeat delete
        b.addAction(UIAction { [weak self] _ in
            self?.deleteTimer?.invalidate()
            self?.deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { _ in
                self?.deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.06, repeats: true) { _ in
                    self?.textDocumentProxy.deleteBackward()
                }
            }
        }, for: .touchDown)
        for event: UIControl.Event in [.touchUpInside, .touchUpOutside, .touchCancel] {
            b.addAction(UIAction { [weak self] _ in self?.deleteTimer?.invalidate() }, for: event)
        }
        return b
    }

    private func returnKey(height: CGFloat? = nil) -> KeyButton {
        let b = makeKey(symbol: "arrow.turn.down.left", function: true) { [weak self] in
            self?.textDocumentProxy.insertText("\n")
        }
        if let height {
            // Tall return: default height constraint hata kar bari lagao
            b.constraints.filter { $0.firstAttribute == .height }.forEach { $0.isActive = false }
            b.heightAnchor.constraint(equalToConstant: height).isActive = true
        }
        return b
    }

    private func emojiKey() -> KeyButton {
        makeKey(symbol: "face.smiling", function: true) { [weak self] in
            self?.insert("\u{1f600}")
        }
    }

    private func insert(_ text: String) {
        // Letter aur newline ALAG ALAG insertText calls mein bhejo.
        // Yalla jaisi apps UITextView delegate mein sirf akela "\n"
        // dekh kar send karti hain; "K\n" ek saath jaye to woh
        // multiline text ban jata hai aur send nahi hota (video mein
        // yahi hua). Newline agli runloop mein (0 delay, koi timer
        // nahi) taake app pehle letter process kar le, phir akela
        // "\n" send trigger kare. Order queue ki wajah se mehfooz hai.
        textDocumentProxy.insertText(text)
        if autoSend {
            DispatchQueue.main.async { [weak self] in
                self?.textDocumentProxy.insertText("\n")
            }
        }
    }

    // MARK: - Layout helpers

    private func hRow(_ views: [UIView], spacing: CGFloat = 6) -> UIStackView {
        let r = UIStackView(arrangedSubviews: views)
        r.axis = .horizontal
        r.spacing = spacing
        r.alignment = .fill
        return r
    }

    /// Sab keys barabar width (pehli key ke barabar).
    private func equalWidths(_ views: [UIView]) {
        guard let first = views.first else { return }
        for v in views.dropFirst() {
            let c = v.widthAnchor.constraint(equalTo: first.widthAnchor); c.priority = .defaultHigh; c.isActive = true
        }
    }

    /// Width multiplier: view ki width = reference * multiplier.
    private func width(_ view: UIView, _ multiplier: CGFloat, of reference: UIView) {
        let c = view.widthAnchor.constraint(equalTo: reference.widthAnchor, multiplier: multiplier); c.priority = .defaultHigh; c.isActive = true
    }

    private func spacer() -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        v.isUserInteractionEnabled = false
        return v
    }

    // MARK: - Header (suggestion-bar style, Auto-Send toggle)

    private func headerBar() -> UIView {
        let bar = UIView()
        bar.heightAnchor.constraint(equalToConstant: 30).isActive = true
        let globe = makeKey(symbol: "globe", function: true) { [weak self] in
            self?.advanceToNextInputMode()
        }
        globe.constraints.filter { $0.firstAttribute == .height }.forEach { $0.isActive = false }
        globe.heightAnchor.constraint(equalToConstant: 30).isActive = true
        globe.isHidden = !needsInputModeSwitchKey
        globe.widthAnchor.constraint(equalToConstant: 44).isActive = true
        globeButton = globe
        globe.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(globe)
        NSLayoutConstraint.activate([
            globe.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            globe.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
        ])
        let toggle = UIButton(type: .custom)
        toggle.setTitle(autoSend ? "Auto-Send: ON" : "Auto-Send: OFF", for: .normal)
        toggle.setTitleColor(autoSend ? .systemGreen : .systemGray, for: .normal)
        toggle.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        toggle.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.autoSend.toggle()
            self.defaults.set(self.autoSend, forKey: "auto_send_enabled")
            self.buildKeyboard()
        }, for: .touchDown)
        toggle.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(toggle)
        NSLayoutConstraint.activate([
            toggle.centerXAnchor.constraint(equalTo: bar.centerXAnchor),
            toggle.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
        ])
        return bar
    }

    // MARK: - English keyboard (screenshot jaisa)

    private func lettersRows() -> [UIView] {
        letterButtons = []

        // Row 1: Q W E R T Y U I O P
        let row1Keys = "QWERTYUIOP".map { letterKey(String($0)) }
        equalWidths(row1Keys)
        let row1 = hRow(row1Keys)

        // Row 2: (inset) A S D F G H J K L (inset)
        let row2Keys = "ASDFGHJKL".map { letterKey(String($0)) }
        equalWidths(row2Keys)
        let leftSpacer = spacer(), rightSpacer = spacer()
        if let first = row2Keys.first { width(leftSpacer, 0.5, of: first); width(rightSpacer, 0.5, of: first) }
        let row2 = hRow([leftSpacer] + row2Keys + [rightSpacer])

        // Row 3: [shift] Z X C V B N M [delete]
        let shift = makeKey(symbol: uppercase ? "arrow.up.fill" : "arrow.up", function: true) { [weak self] in
            guard let self else { return }
            self.uppercase.toggle()
            self.refreshCase()
        }
        shiftButton = shift
        let row3Keys = "ZXCVBNM".map { letterKey(String($0)) }
        equalWidths(row3Keys)
        let del = deleteKey()
        if let first = row3Keys.first { width(shift, 1.5, of: first); width(del, 1.5, of: first) }
        let row3 = hRow([shift] + row3Keys + [del])

        // Bottom: [123] [emoji] [space wide] [return]
        let num = makeKey(title: "123", fontSize: 17, function: true) { [weak self] in
            self?.mode = .digits
            self?.buildKeyboard()
        }
        let emoji = emojiKey()
        let space = makeKey(title: "space", fontSize: 15, function: false) { [weak self] in
            self?.textDocumentProxy.insertText(" ")
        }
        space.setTitleColor(UIColor(white: 0.75, alpha: 1), for: .normal)
        let ret = returnKey()
        width(emoji, 1.0, of: num)
        width(space, 3.9, of: num)
        width(ret, 1.85, of: num)
        let row4 = hRow([num, emoji, space, ret])

        return [row1, row2, row3, row4]
    }

    private func refreshCase() {
        for (button, letter) in letterButtons {
            button.setTitle(uppercase ? letter : letter.lowercased(), for: .normal)
        }
        let cfg = UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)
        shiftButton?.setImage(
            UIImage(systemName: uppercase ? "arrow.up.fill" : "arrow.up", withConfiguration: cfg),
            for: .normal)
    }

    // MARK: - Digits / symbols keypad (5 column, tall return)

    private func keypadRows(symbols: Bool) -> [UIView] {
        // Har cell: (title, action) — delete/return/emoji alag bante hain
        func cell(_ title: String) -> KeyButton {
            switch title {
            case "ABC":
                return makeKey(title: "ABC", fontSize: 17, function: true) { [weak self] in
                    self?.mode = .letters
                    self?.buildKeyboard()
                }
            case "123":
                return makeKey(title: "123", fontSize: 17, function: true) { [weak self] in
                    self?.mode = .digits
                    self?.buildKeyboard()
                }
            case "#@$", "More":
                return makeKey(title: title, fontSize: 16, function: true) { [weak self] in
                    self?.mode = .symbols
                    self?.buildKeyboard()
                }
            case "Space":
                let b = makeKey(title: "Space", fontSize: 16, function: false) { [weak self] in
                    self?.textDocumentProxy.insertText(" ")
                }
                return b
            case ".,:":
                return makeKey(title: ".,:", fontSize: 20) { [weak self] in self?.insert(".") }
            default:
                return makeKey(title: title, fontSize: 27) { [weak self] in self?.insert(title) }
            }
        }

        let grid: [[String]] = symbols
            ? [["123", "!", "@", "#"],
               ["#@$", "$", "%", "^"],
               ["ABC", "&", "*", "("],
               ["EMOJI", ".,:", ")", "Space"]]
            : [["123", "1", "2", "3"],
               ["#@$", "4", "5", "6"],
               ["ABC", "7", "8", "9"],
               ["EMOJI", ".,:", "0", "Space"]]

        func gridRow(_ titles: [String]) -> (row: UIStackView, keys: [KeyButton]) {
            let keys = titles.map { $0 == "EMOJI" ? emojiKey() : cell($0) }
            equalWidths(keys)
            return (hRow(keys), keys)
        }

        // Row 1 + delete, Row 2 + More
        let (r1, r1Keys) = gridRow(grid[0])
        let del = deleteKey()
        if let first = r1Keys.first { width(del, 1.0, of: first) }
        let row1 = hRow([r1, del])
        // r1 ko 4 columns ki jagah do: uski width delete se 4x (+spacing takreeban)
        let c1 = NSLayoutConstraint(item: r1, attribute: .width, relatedBy: .equal,
                           toItem: del, attribute: .width, multiplier: 4, constant: 18); c1.priority = .defaultHigh; c1.isActive = true

        let (r2, _) = gridRow(grid[1])
        let more = symbols
            ? makeKey(title: "123", fontSize: 17, function: true) { [weak self] in
                self?.mode = .digits
                self?.buildKeyboard()
            }
            : cell("More")
        width(more, 1.0, of: del)
        let row2 = hRow([r2, more])
        let c2 = NSLayoutConstraint(item: r2, attribute: .width, relatedBy: .equal,
                           toItem: more, attribute: .width, multiplier: 4, constant: 18); c2.priority = .defaultHigh; c2.isActive = true

        // Rows 3-4 (4 columns) + tall return (2 rows)
        let (r3, _) = gridRow(grid[2])
        let (r4, _) = gridRow(grid[3])
        let leftStack = UIStackView(arrangedSubviews: [r3, r4])
        leftStack.axis = .vertical
        leftStack.spacing = 8
        let tallReturn = returnKey(height: keyHeight * 2 + 8)
        width(tallReturn, 1.0, of: del)
        let bottom = hRow([leftStack, tallReturn])
        let c3 = NSLayoutConstraint(item: leftStack, attribute: .width, relatedBy: .equal,
                           toItem: tallReturn, attribute: .width, multiplier: 4, constant: 18); c3.priority = .defaultHigh; c3.isActive = true

        return [row1, row2, bottom]
    }

    // MARK: - Build

    private func buildKeyboard() {
        rootStack?.removeFromSuperview()
        view.backgroundColor = bgColor
        let rows: [UIView]
        switch mode {
        case .letters: rows = lettersRows()
        case .digits: rows = keypadRows(symbols: false)
        case .symbols: rows = keypadRows(symbols: true)
        }
        let stack = UIStackView(arrangedSubviews: [headerBar()] + rows)
        stack.axis = .vertical
        stack.spacing = 7
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        rootStack = stack
        // Explicit height: header 30 + 4 rows x 46 + spacing. Bina is ke
        // host chhoti height deta hai aur constraints takrate hain.
        if heightConstraint == nil {
            let hc = view.heightAnchor.constraint(equalToConstant: 252)
            hc.priority = UILayoutPriority(999)
            hc.isActive = true
            heightConstraint = hc
        }
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 5),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -5),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 2),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -4),
        ])
    }
}
