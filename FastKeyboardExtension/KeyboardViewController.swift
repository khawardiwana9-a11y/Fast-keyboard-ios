import UIKit

// Fast Keyboard v1.5 — minimal bulletproof keyboard extension.
// Frame-based layout only: no AutoLayout stacks, no SF Symbols,
// no App Group, no timers. iPhone dark keyboard jaisa design.
// Auto-Send ON: letter pehle, phir newline alag insertText mein
// (Yalla akela "\n" dekh kar send karta hai), zero delay.

class KeyboardViewController: UIInputViewController {

    private struct Key {
        let title: String
        let action: String   // insert text, ya special: DEL RET SHIFT NUM ABC SYM SPACE EMOJI GLOBE TOGGLE
        var col: CGFloat
        var row: CGFloat
        var colSpan: CGFloat = 1
        var rowSpan: CGFloat = 1
        var function = false
        var fontSize: CGFloat = 23
    }

    private var mode = 0            // 0 letters, 1 digits, 2 symbols
    private var uppercase = true
    private var autoSend = true
    private var keys: [Key] = []
    private var buttons: [UIButton] = []
    private var totalCols: CGFloat = 10
    private let headerH: CGFloat = 30
    private var heightSet = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1)
        autoSend = UserDefaults.standard.object(forKey: "auto_send_enabled") == nil
            ? true : UserDefaults.standard.bool(forKey: "auto_send_enabled")
        rebuild()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if !heightSet {
            heightSet = true
            let hc = view.heightAnchor.constraint(equalToConstant: 246)
            hc.priority = UILayoutPriority(999)
            hc.isActive = true
        }
    }

    // MARK: - Key definitions

    private func rebuild() {
        for b in buttons { b.removeFromSuperview() }
        buttons = []
        keys = []

        // Header: globe + Auto-Send toggle
        keys.append(Key(title: "\u{1f310}", action: "GLOBE", col: 0, row: -1, colSpan: 1.2, function: true, fontSize: 17))
        keys.append(Key(title: autoSend ? "Auto-Send: ON" : "Auto-Send: OFF",
                        action: "TOGGLE", col: 3.4, row: -1, colSpan: 3.2, function: true, fontSize: 14))

        if mode == 0 {
            totalCols = 10
            let rows = ["QWERTYUIOP", "ASDFGHJKL"]
            for (r, rowStr) in rows.enumerated() {
                let offset: CGFloat = r == 1 ? 0.5 : 0
                for (i, ch) in rowStr.enumerated() {
                    let letter = String(ch)
                    keys.append(Key(title: uppercase ? letter : letter.lowercased(),
                                    action: uppercase ? letter : letter.lowercased(),
                                    col: offset + CGFloat(i), row: CGFloat(r)))
                }
            }
            keys.append(Key(title: "\u{21e7}", action: "SHIFT", col: 0, row: 2, colSpan: 1.35, function: true))
            for (i, ch) in "ZXCVBNM".enumerated() {
                let letter = String(ch)
                keys.append(Key(title: uppercase ? letter : letter.lowercased(),
                                action: uppercase ? letter : letter.lowercased(),
                                col: 1.5 + CGFloat(i), row: 2))
            }
            keys.append(Key(title: "\u{232b}", action: "DEL", col: 8.65, row: 2, colSpan: 1.35, function: true))
            keys.append(Key(title: "123", action: "NUM", col: 0, row: 3, colSpan: 1.35, function: true, fontSize: 17))
            keys.append(Key(title: "\u{1f600}", action: "EMOJI", col: 1.5, row: 3, colSpan: 1.1, function: true, fontSize: 19))
            keys.append(Key(title: "space", action: "SPACE", col: 2.75, row: 3, colSpan: 4.5, fontSize: 15))
            keys.append(Key(title: "\u{23ce}", action: "RET", col: 7.4, row: 3, colSpan: 2.6, function: true))
        } else {
            totalCols = 5
            let grid: [[String]] = mode == 1
                ? [["123", "1", "2", "3", "DEL"],
                   ["#@$", "4", "5", "6", "More"],
                   ["ABC", "7", "8", "9", "RET"],
                   ["EMOJI", ".,:", "0", "Space", ""]]
                : [["123", "!", "@", "#", "DEL"],
                   ["#@$", "$", "%", "^", "123"],
                   ["ABC", "&", "*", "(", "RET"],
                   ["EMOJI", ".,:", ")", "Space", ""]]
            for (r, rowArr) in grid.enumerated() {
                for (c, title) in rowArr.enumerated() {
                    if title.isEmpty { continue }
                    var action = title
                    var label = title
                    var function = false
                    var font: CGFloat = 26
                    switch title {
                    case "DEL": label = "\u{232b}"; function = true
                    case "RET": label = "\u{23ce}"; function = true
                    case "EMOJI": label = "\u{1f600}"; function = true; font = 20
                    case "123": action = "NUM"; function = true; font = 17
                    case "ABC": function = true; font = 17
                    case "#@$", "More": action = "SYM"; function = true; font = 16
                    case "Space": action = "SPACE"; font = 16
                    case ".,:": action = "."; font = 20
                    default: break
                    }
                    var key = Key(title: label, action: action, col: CGFloat(c), row: CGFloat(r),
                                  function: function, fontSize: font)
                    if title == "RET" { key.rowSpan = 2 }   // tall return
                    keys.append(key)
                }
            }
        }

        for key in keys {
            let b = UIButton(type: .custom)
            b.setTitle(key.title, for: .normal)
            b.setTitleColor(key.action == "TOGGLE"
                ? (autoSend ? UIColor.systemGreen : UIColor.systemGray) : UIColor.white,
                for: .normal)
            b.titleLabel?.font = UIFont.systemFont(ofSize: key.fontSize)
            b.backgroundColor = key.function
                ? UIColor(red: 0.23, green: 0.23, blue: 0.24, alpha: 1)
                : UIColor(red: 0.28, green: 0.28, blue: 0.29, alpha: 1)
            b.layer.cornerRadius = 7
            b.tag = buttons.count
            // Ungli lagte hi drop — touch-up ka wait nahi, zero delay.
            b.addTarget(self, action: #selector(keyDown(_:)), for: .touchDown)
            view.addSubview(b)
            buttons.append(b)
        }
        layoutKeys()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutKeys()
    }

    private func layoutKeys() {
        let w = view.bounds.width
        let h = view.bounds.height
        guard w > 0, h > headerH else { return }
        let gap: CGFloat = 6
        let cols = mode == 0 ? totalCols : 5
        let cellW = (w - gap * (cols + 1)) / cols
        let rowsH = h - headerH
        let cellH = (rowsH - gap * 5) / 4
        for (i, key) in keys.enumerated() {
            guard i < buttons.count else { break }
            if key.row < 0 {
                // header
                let hw = w / 10
                buttons[i].frame = CGRect(x: gap + key.col * hw, y: 2,
                                          width: key.colSpan * hw - gap, height: headerH - 4)
            } else {
                buttons[i].frame = CGRect(
                    x: gap + key.col * (cellW + gap),
                    y: headerH + gap + key.row * (cellH + gap),
                    width: key.colSpan * cellW + (key.colSpan - 1) * gap,
                    height: key.rowSpan * cellH + (key.rowSpan - 1) * gap)
            }
        }
    }

    // MARK: - Actions

    @objc private func keyDown(_ sender: UIButton) {
        guard sender.tag >= 0, sender.tag < keys.count else { return }
        let action = keys[sender.tag].action
        switch action {
        case "DEL":
            textDocumentProxy.deleteBackward()
        case "RET":
            textDocumentProxy.insertText("\n")
        case "SPACE":
            textDocumentProxy.insertText(" ")
        case "SHIFT":
            uppercase.toggle(); rebuild()
        case "NUM":
            mode = 1; rebuild()
        case "ABC":
            mode = 0; rebuild()
        case "SYM":
            mode = 2; rebuild()
        case "EMOJI":
            insert("\u{1f600}")
        case "GLOBE":
            advanceToNextInputMode()
        case "TOGGLE":
            autoSend.toggle()
            UserDefaults.standard.set(autoSend, forKey: "auto_send_enabled")
            rebuild()
        default:
            insert(action)
        }
    }

    private func insert(_ text: String) {
        // Letter pehle, newline alag — Yalla akela "\n" send karta hai.
        textDocumentProxy.insertText(text)
        if autoSend {
            DispatchQueue.main.async { [weak self] in
                self?.textDocumentProxy.insertText("\n")
            }
        }
    }
}
