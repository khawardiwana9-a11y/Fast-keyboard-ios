import UIKit

// Fast Keyboard v1.3 — minimal bulletproof keyboard extension.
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
        var fontSize: CGFloat = 31
    }

    private var mode = 0            // 0 letters, 1 digits, 2 symbols
    private var uppercase = true
    private var autoSend = true
    private var alphabetLimit = 1
    private var alphabetCount = 0
    private var keys: [Key] = []
    private var buttons: [UIButton] = []
    private var totalCols: CGFloat = 10
    private let headerH: CGFloat = 28
    private var heightSet = false
    private var bgView: UIImageView?
    private var arLabel: UILabel?
    private var unlocked = false
    private var enteredCode = ""
    private var lockTitle: UILabel?
    private var lockDots: UILabel?
    private var lockMsg: UILabel?
    private var lockButtons: [UIButton] = []
    private var lockActions: [String] = []
    private var previewView: UIView?
    private var previewLabel: UILabel?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black
        // Background picture lazily + guarded: agar image fail ho to bhi keyboard khulega.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self = self, self.bgView == nil, self.view.bounds.width > 0,
                  let data = Data(base64Encoded: BgImage.base64, options: .ignoreUnknownCharacters),
                  data.count > 0, let img = UIImage(data: data) else { return }
            let iv = UIImageView(image: img)
            iv.contentMode = .scaleAspectFill
            iv.clipsToBounds = true
            iv.alpha = 0.85
            iv.frame = self.view.bounds
            self.view.insertSubview(iv, at: 0)
            self.bgView = iv
        }
        let dim = UIView()
        dim.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        dim.tag = 9991
        view.addSubview(dim)
        let lab = UILabel()
        lab.text = "\u{13029}\u{1d400}\u{1d411}\u{1302a}"
        lab.textColor = UIColor.white
        lab.font = UIFont.boldSystemFont(ofSize: 21)
        lab.textAlignment = .center
        lab.shadowColor = UIColor.black
        lab.shadowOffset = CGSize(width: 0, height: 1)
        view.addSubview(lab)
        arLabel = lab
        autoSend = UserDefaults.standard.object(forKey: "auto_send_enabled") == nil
            ? true : UserDefaults.standard.bool(forKey: "auto_send_enabled")
        unlocked = UserDefaults.standard.bool(forKey: "ar_unlocked_v2")
        let savedLimit = UserDefaults.standard.integer(forKey: "alphabet_limit")
        alphabetLimit = savedLimit == 0 ? 1 : min(20, max(1, savedLimit))
        rebuild()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if !heightSet {
            heightSet = true
            let hc = view.heightAnchor.constraint(equalToConstant: 320)
            hc.priority = UILayoutPriority(750)
            hc.isActive = true
        }
    }

    // MARK: - Key definitions

    private func rebuild() {
        hidePreview()
        for b in buttons { b.removeFromSuperview() }
        buttons = []
        keys = []
        for b in lockButtons { b.removeFromSuperview() }
        lockButtons = []; lockActions = []
        lockTitle?.removeFromSuperview(); lockTitle = nil
        lockDots?.removeFromSuperview(); lockDots = nil
        lockMsg?.removeFromSuperview(); lockMsg = nil
        if !unlocked { buildLock(); return }

        // Header: globe + alphabet limit selector + Auto-Send toggle
        keys.append(Key(title: "\u{1f310}", action: "GLOBE", col: 0, row: -1, colSpan: 1.0, function: true, fontSize: 17))
        keys.append(Key(title: "-", action: "LIMIT_MINUS", col: 1.1, row: -1, colSpan: 0.7, function: true, fontSize: 18))
        keys.append(Key(title: "Limit: \(alphabetLimit)", action: "LIMIT_PLUS", col: 1.9, row: -1, colSpan: 1.9, function: true, fontSize: 14))
        keys.append(Key(title: "+", action: "LIMIT_PLUS", col: 3.9, row: -1, colSpan: 0.7, function: true, fontSize: 18))
        keys.append(Key(title: autoSend ? "Auto: ON" : "Auto: OFF",
                        action: "TOGGLE", col: 4.7, row: -1, colSpan: 2.0, function: true, fontSize: 13))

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
            keys.append(Key(title: "\u{21e7}", action: "SHIFT", col: 0, row: 2, colSpan: 1.15, function: true, fontSize: 20))
            for (i, ch) in "ZXCVBNM".enumerated() {
                let letter = String(ch)
                keys.append(Key(title: uppercase ? letter : letter.lowercased(),
                                action: uppercase ? letter : letter.lowercased(),
                                col: 1.3 + CGFloat(i), row: 2))
            }
            keys.append(Key(title: "\u{232b}", action: "DEL", col: 8.85, row: 2, colSpan: 1.15, function: true, fontSize: 20))
            keys.append(Key(title: "123", action: "NUM", col: 0, row: 3, colSpan: 1.1, function: true, fontSize: 15))
            keys.append(Key(title: "\u{1f600}", action: "EMOJI", col: 1.2, row: 3, colSpan: 0.9, function: true, fontSize: 17))
            keys.append(Key(title: "space", action: "SPACE", col: 2.2, row: 3, colSpan: 5.2, fontSize: 15))
            keys.append(Key(title: "\u{23ce}", action: "RET", col: 7.6, row: 3, colSpan: 2.4, function: true, fontSize: 32))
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
                    var font: CGFloat = 38
                    switch title {
                    case "DEL": label = "\u{232b}"; function = true; font = 20
                    case "RET": label = "\u{23ce}"; function = true; font = 34
                    case "EMOJI": label = "\u{1f600}"; function = true; font = 16
                    case "123": action = "NUM"; function = true; font = 14
                    case "ABC": function = true; font = 14
                    case "#@$", "More": action = "SYM"; function = true; font = 13
                    case "Space": action = "SPACE"; font = 13
                    case ".,:": action = "."; font = 22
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
                ? (autoSend ? UIColor.systemGreen : UIColor.systemGray)
                : (key.action.hasPrefix("LIMIT") ? UIColor.systemYellow : UIColor.white),
                for: .normal)
            b.titleLabel?.font = UIFont.boldSystemFont(ofSize: key.fontSize)
            b.titleLabel?.shadowColor = UIColor.black
            b.titleLabel?.shadowOffset = CGSize(width: 0, height: 1)
            b.backgroundColor = key.action == "RET"
                ? UIColor(red: 0.05, green: 0.45, blue: 0.95, alpha: 0.95)
                : (key.function
                ? UIColor(red: 0.10, green: 0.10, blue: 0.11, alpha: 0.88)
                : UIColor(red: 0.13, green: 0.13, blue: 0.14, alpha: 0.90))
            b.layer.cornerRadius = 9
            b.tag = buttons.count
            // Ungli lagte hi drop — touch-up ka wait nahi, zero delay.
            b.addTarget(self, action: #selector(keyDown(_:)), for: .touchDown)
            b.addTarget(self, action: #selector(keyUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
            view.addSubview(b)
            buttons.append(b)
        }
        layoutKeys()
    }

    private func buildLock() {
        let title = UILabel()
        title.text = "Code daalo"
        title.textColor = UIColor.white
        title.font = UIFont.boldSystemFont(ofSize: 24)
        title.textAlignment = .center
        title.shadowColor = UIColor.black; title.shadowOffset = CGSize(width: 0, height: 1)
        view.addSubview(title); lockTitle = title
        let dots = UILabel()
        dots.textColor = UIColor.white
        dots.font = UIFont.boldSystemFont(ofSize: 34)
        dots.textAlignment = .center
        dots.shadowColor = UIColor.black; dots.shadowOffset = CGSize(width: 0, height: 1)
        view.addSubview(dots); lockDots = dots
        let msg = UILabel()
        msg.textColor = UIColor.systemRed
        msg.font = UIFont.boldSystemFont(ofSize: 15)
        msg.textAlignment = .center
        view.addSubview(msg); lockMsg = msg
        updateDots()
        let pad = ["1","2","3","4","5","6","7","8","9","@","0","DEL","GLOBE"]
        for item in pad {
            let b = UIButton(type: .custom)
            b.setTitle(item == "DEL" ? "\u{232b}" : (item == "GLOBE" ? "\u{1f310}" : item), for: .normal)
            b.setTitleColor(UIColor.white, for: .normal)
            b.titleLabel?.font = UIFont.boldSystemFont(ofSize: 42)
            b.backgroundColor = UIColor(red: 0.10, green: 0.10, blue: 0.11, alpha: 0.90)
            b.layer.cornerRadius = 10
            b.tag = lockButtons.count
            b.addTarget(self, action: #selector(lockDown(_:)), for: .touchDown)
            view.addSubview(b)
            lockButtons.append(b); lockActions.append(item)
        }
        layoutKeys()
    }

    private func updateDots() {
        var t = ""
        for i in 0..<10 {
            if i < enteredCode.count { t += "\u{25cf} " } else { t += "\u{25cb} " }
        }
        lockDots?.text = t
    }

    @objc private func lockDown(_ sender: UIButton) {
        guard sender.tag >= 0, sender.tag < lockActions.count else { return }
        let a = lockActions[sender.tag]
        if a == "GLOBE" { advanceToNextInputMode(); return }
        if a == "DEL" {
            if !enteredCode.isEmpty { enteredCode.removeLast() }
            lockMsg?.text = ""; updateDots(); return
        }
        guard enteredCode.count < 8 else { return }
        enteredCode += a
        updateDots()
        if enteredCode.count == 8 {
            if enteredCode == "@7630614" {
                UserDefaults.standard.set(true, forKey: "ar_unlocked_v2")
                unlocked = true
                enteredCode = ""
                rebuild()
            } else {
                lockMsg?.text = "Ghalat code, dobara try karo"
                enteredCode = ""
                updateDots()
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutKeys()
    }

    private func layoutKeys() {
        let w = view.bounds.width
        let h = view.bounds.height
        guard w > 0, h > headerH else { return }
        bgView?.frame = view.bounds
        if let dim = view.viewWithTag(9991) { dim.frame = view.bounds }
        arLabel?.frame = CGRect(x: w * 0.68, y: 0, width: w * 0.31, height: headerH)
        if !unlocked {
            lockTitle?.frame = CGRect(x: 0, y: headerH, width: w, height: 30)
            lockDots?.frame = CGRect(x: 0, y: headerH + 30, width: w, height: 36)
            lockMsg?.frame = CGRect(x: 0, y: headerH + 66, width: w, height: 20)
            let gapL: CGFloat = 6
            let padTop = headerH + 88
            let cellWL = max(10, (w * 0.84 - gapL * 4) / 3)
            let cellHL = max(10, (h - padTop - gapL * 5) / 4)
            let startX = w * 0.08
            for (i, b) in lockButtons.enumerated() {
                if i >= 12 { b.frame = CGRect(x: 6, y: 2, width: 44, height: headerH - 4); continue }
                let c = CGFloat(i % 3); let r = CGFloat(i / 3)
                b.frame = CGRect(x: startX + gapL + c * (cellWL + gapL),
                                 y: padTop + gapL + r * (cellHL + gapL),
                                 width: cellWL, height: cellHL)
            }
            return
        }
        let gap: CGFloat = 3
        let cols = mode == 0 ? totalCols : 5
        let cellW = max(10, (w - gap * (cols + 1)) / cols)
        let rowsH = h - headerH
        let cellH = max(10, (rowsH - gap * 5) / 4)
        for (i, key) in keys.enumerated() {
            guard i < buttons.count else { break }
            if key.row < 0 {
                // header
                let hw = w / 10
                buttons[i].frame = CGRect(x: gap + key.col * hw, y: 2,
                                          width: key.colSpan * hw - gap, height: headerH - 4)
            } else if mode == 0 {
                buttons[i].frame = CGRect(
                    x: gap + key.col * (cellW + gap),
                    y: headerH + gap + key.row * (cellH + gap),
                    width: key.colSpan * cellW + (key.colSpan - 1) * gap,
                    height: key.rowSpan * cellH + (key.rowSpan - 1) * gap)
            } else {
                // Digits baray: side columns patlay, number columns choray
                let weights: [CGFloat] = [0.55, 1.22, 1.22, 1.22, 0.80]
                let unit = (w - gap * 6) / weights.reduce(0, +)
                let c = min(max(Int(key.col), 0), weights.count - 1)
                var x = gap
                for j in 0..<c { x += weights[j] * unit + gap }
                buttons[i].frame = CGRect(
                    x: x,
                    y: headerH + gap + key.row * (cellH + gap),
                    width: weights[c] * unit,
                    height: key.rowSpan * cellH + (key.rowSpan - 1) * gap)
            }
        }
    }

    // MARK: - Actions

    @objc private func keyUp(_ sender: UIButton) {
        hidePreview()
    }

    private func showPreview(for sender: UIButton, title: String) {
        hidePreview()
        let pw = max(52, sender.frame.width * 1.55)
        let ph: CGFloat = 66
        var x = sender.frame.midX - pw / 2
        x = min(max(2, x), max(2, view.bounds.width - pw - 2))
        let y = max(0, sender.frame.minY - ph - 2)
        let bubble = UIView(frame: CGRect(x: x, y: y, width: pw, height: ph))
        bubble.backgroundColor = UIColor(red: 0.32, green: 0.32, blue: 0.34, alpha: 0.97)
        bubble.layer.cornerRadius = 13
        bubble.layer.shadowColor = UIColor.black.cgColor
        bubble.layer.shadowOpacity = 0.45
        bubble.layer.shadowRadius = 6
        bubble.layer.shadowOffset = CGSize(width: 0, height: 2)
        bubble.isUserInteractionEnabled = false
        let lab = UILabel(frame: bubble.bounds)
        lab.text = title
        lab.textColor = UIColor.white
        lab.font = UIFont.systemFont(ofSize: 38)
        lab.textAlignment = .center
        lab.isUserInteractionEnabled = false
        bubble.addSubview(lab)
        view.addSubview(bubble)
        view.bringSubviewToFront(bubble)
        previewView = bubble
        previewLabel = lab
    }

    private func hidePreview() {
        previewView?.removeFromSuperview()
        previewView = nil
        previewLabel = nil
    }

    @objc private func keyDown(_ sender: UIButton) {
        guard sender.tag >= 0, sender.tag < keys.count else { return }
        let key = keys[sender.tag]
        let action = key.action
        // iPhone jaisa bara letter popup, sirf character keys par.
        if action.count == 1 {
            showPreview(for: sender, title: key.title)
        }
        switch action {
        case "DEL":
            textDocumentProxy.deleteBackward()
            if alphabetCount > 0 { alphabetCount -= 1 }
        case "RET":
            textDocumentProxy.insertText("\n")
            alphabetCount = 0
        case "SPACE":
            textDocumentProxy.insertText(" ")
            alphabetCount = 0
        case "LIMIT_MINUS":
            alphabetLimit = max(1, alphabetLimit - 1)
            alphabetCount = 0
            UserDefaults.standard.set(alphabetLimit, forKey: "alphabet_limit")
            rebuild()
        case "LIMIT_PLUS":
            alphabetLimit = min(20, alphabetLimit + 1)
            alphabetCount = 0
            UserDefaults.standard.set(alphabetLimit, forKey: "alphabet_limit")
            rebuild()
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
            alphabetCount = 0
            UserDefaults.standard.set(autoSend, forKey: "auto_send_enabled")
            rebuild()
        default:
            insert(action)
        }
    }

    private func insert(_ text: String) {
        // Letter pehle, newline alag — Yalla akela "\n" send karta hai.
        textDocumentProxy.insertText(text)
        guard autoSend else { return }
        // Limit alphabet, digits aur symbols sab par same kaam karta hai.
        // Emoji count nahi hota.
        let countable = CharacterSet.alphanumerics.union(CharacterSet.punctuationCharacters).union(CharacterSet.symbols)
        let isCountable = text.count == 1 && text.rangeOfCharacter(from: countable) != nil
        if alphabetLimit <= 1 {
            if isCountable {
                alphabetCount = 0
                DispatchQueue.main.async { [weak self] in
                    self?.textDocumentProxy.insertText("\n")
                }
            }
        } else if isCountable {
            alphabetCount += 1
            if alphabetCount >= alphabetLimit {
                alphabetCount = 0
                DispatchQueue.main.async { [weak self] in
                    self?.textDocumentProxy.insertText("\n")
                }
            }
        }
    }
}
