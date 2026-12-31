import UIKit

// Fast Keyboard extension
// Note: iOS keyboard kisi doosri app (Yalla Ludo) ka Send button
// nahi daba sakta - Apple ne ye rok rakha hai. Auto-Send ON ho to
// har letter ke baad newline insert hota hai; jin apps mein
// return = send hota hai wahan message khud chala jayega.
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
    private var numericMode = false
    private var stack: UIStackView!

    override func viewDidLoad() {
        super.viewDidLoad()
        loadAutoSend()
        buildKeyboard()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadAutoSend()
    }

    private func key(_ title: String, action: @escaping () -> Void) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.baseBackgroundColor = UIColor(white: 0.22, alpha: 1)
        config.baseForegroundColor = .white
        config.cornerStyle = .medium
        config.title = title
        let button = UIButton(configuration: config)
        button.titleLabel?.font = .systemFont(ofSize: 22)
        button.heightAnchor.constraint(equalToConstant: 52).isActive = true
        button.addAction(UIAction { _ in action() }, for: .touchDown)
        return button
    }

    private func row(_ buttons: [UIButton]) -> UIStackView {
        let r = UIStackView(arrangedSubviews: buttons)
        r.axis = .horizontal; r.spacing = 6; r.distribution = .fillEqually
        return r
    }

    private func insert(_ text: String) {
        // 0 delay: koi timer/debounce nahi, touch-down par foran drop.
        // Letter + newline ek hi insertText call mein (do calls se tez).
        textDocumentProxy.insertText(autoSend ? text + "\n" : text)
    }

    private func send() {
        // iPhone-style return/send button
        textDocumentProxy.insertText("\n")
    }

    private func buildKeyboard() {
        stack?.removeFromSuperview()
        view.backgroundColor = UIColor(white: 0.08, alpha: 1)
        let rows: [UIStackView]
        if numericMode {
            // iPhone numeric keypad jaisa layout
            rows = [
                row([key("123") {}, key("1") { self.insert("1") },
                     key("2") { self.insert("2") }, key("3") { self.insert("3") },
                     key("\u{232b}") { self.textDocumentProxy.deleteBackward() }]),
                row([key("#@$") { self.insert("#") }, key("4") { self.insert("4") },
                     key("5") { self.insert("5") }, key("6") { self.insert("6") },
                     key("More") { self.insert("@") }]),
                row([key("ABC") { self.numericMode = false; self.buildKeyboard() },
                     key("7") { self.insert("7") }, key("8") { self.insert("8") },
                     key("9") { self.insert("9") },
                     key("\u{23ce}") { self.send() }]),
                row([key("\u{263a}") { self.insert("\u{263a}") },
                     key(".,:") { self.insert(".") }, key("0") { self.insert("0") },
                     key("Space") { self.textDocumentProxy.insertText(" ") },
                     key("\u{23ce}") { self.send() }]),
            ]
        } else {
            let letters = ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]
            var letterRows = letters.map { line in
                row(line.map { ch in key(String(ch)) { self.insert(String(ch)) } })
            }
            letterRows.append(row([
                key("123") { self.numericMode = true; self.buildKeyboard() },
                key("Space") { self.textDocumentProxy.insertText(" ") },
                key("\u{232b}") { self.textDocumentProxy.deleteBackward() },
                key("\u{23ce} Send") { self.send() },
            ]))
            rows = letterRows
        }
        // Auto-Send toggle header
        let toggle = key(autoSend ? "Auto-Send: ON" : "Auto-Send: OFF") {
            self.autoSend.toggle()
            self.defaults.set(self.autoSend, forKey: "auto_send_enabled")
            self.buildKeyboard()
        }
        toggle.configuration?.baseBackgroundColor = autoSend ? .systemGreen : .systemGray
        stack = UIStackView(arrangedSubviews: [toggle] + rows)
        stack.axis = .vertical; stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -6),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -6),
        ])
    }
}
