import UIKit

// Fast Keyboard v1.9 TEST — diagnostic ultra-minimal extension.
// Plain QWERTY only: no picture, no code lock, no labels, no digits page.
// Frame layout only. Instant drop: letter, then separate newline.
class KeyboardViewController: UIInputViewController {
    private var buttons: [UIButton] = []
    private var actions: [String] = []
    private var heightSet = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.darkGray
        let rows = ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]
        for row in rows {
            for ch in row { addKey(String(ch), String(ch)) }
        }
        addKey("\u{232b}", "DEL")
        addKey("\u{1f310}", "GLOBE")
        addKey("space", "SPACE")
        addKey("\u{23ce}", "RET")
    }

    private func addKey(_ title: String, _ action: String) {
        let b = UIButton(type: .custom)
        b.setTitle(title, for: .normal)
        b.setTitleColor(.white, for: .normal)
        b.titleLabel?.font = UIFont.boldSystemFont(ofSize: 22)
        b.backgroundColor = UIColor(white: 0.25, alpha: 1)
        b.layer.cornerRadius = 8
        b.tag = buttons.count
        b.addTarget(self, action: #selector(keyDown(_:)), for: .touchDown)
        view.addSubview(b)
        buttons.append(b)
        actions.append(action)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if !heightSet {
            heightSet = true
            let hc = view.heightAnchor.constraint(equalToConstant: 260)
            hc.priority = UILayoutPriority(750)
            hc.isActive = true
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width, h = view.bounds.height
        guard w > 0, h > 0, buttons.count == 30 else { return }
        let gap: CGFloat = 4
        // rows: 10, 9, 7+DEL, GLOBE+space+RET
        let layout: [(start: Int, count: Int, cols: CGFloat)] =
            [(0, 10, 10), (10, 9, 10), (19, 8, 10), (27, 3, 10)]
        let cellH = max(10, (h - gap * 5) / 4)
        for (r, spec) in layout.enumerated() {
            let cellW = max(10, (w - gap * (spec.cols + 1)) / spec.cols)
            let offset = (spec.cols - CGFloat(spec.count)) / 2
            for i in 0..<spec.count {
                var x = gap + (offset + CGFloat(i)) * (cellW + gap)
                var width = cellW
                if r == 3 && i == 1 { width = cellW * 6 + gap * 5 }
                if r == 3 && i == 2 { x = gap + 8 * (cellW + gap); width = cellW * 2 + gap }
                buttons[spec.start + i].frame = CGRect(
                    x: x, y: gap + CGFloat(r) * (cellH + gap),
                    width: width, height: cellH)
            }
        }
    }

    @objc private func keyDown(_ sender: UIButton) {
        guard sender.tag >= 0, sender.tag < actions.count else { return }
        switch actions[sender.tag] {
        case "DEL": textDocumentProxy.deleteBackward()
        case "RET": textDocumentProxy.insertText("\n")
        case "SPACE": textDocumentProxy.insertText(" ")
        case "GLOBE": advanceToNextInputMode()
        default:
            textDocumentProxy.insertText(actions[sender.tag])
            DispatchQueue.main.async { [weak self] in
                self?.textDocumentProxy.insertText("\n")
            }
        }
    }
}
