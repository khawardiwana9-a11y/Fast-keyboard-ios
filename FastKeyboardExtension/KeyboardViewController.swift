import UIKit
import AVFoundation
import AudioToolbox

// Fast Keyboard v1.3 — minimal bulletproof keyboard extension.
// Frame-based layout only: no AutoLayout stacks, no SF Symbols,
// no App Group, no timers. iPhone dark keyboard jaisa design.
// Auto-Send ON: letter pehle, phir newline alag insertText mein
// (Yalla akela "\n" dekh kar send karta hai), zero delay.

class KeyboardViewController: UIInputViewController {

    private struct Key {
        var title: String
        var action: String   // insert text, ya special: DEL RET SHIFT NUM ABC SYM SPACE EMOJI GLOBE TOGGLE
        var col: CGFloat
        var row: CGFloat
        var colSpan: CGFloat = 1
        var rowSpan: CGFloat = 1
        var function = false
        var fontSize: CGFloat = 31
    }

    private var mode = 0            // 0 letters, 1 digits, 2 symbols1, 3 emoji, 4 settings, 5 symbols2
    private var symTapPending = false
    private var punctCycle = 0
    private var lastPunctTap: TimeInterval = 0
    private var manualLower = false
    private var uppercase: Bool { capsLock || shiftOnce || (autoCapNext && !manualLower) }
    private var capsLock = false
    private var shiftOnce = false
    private var autoCapNext = true
    private var lastShiftTap: TimeInterval = 0
    private var typedBuffer = ""
    private var dictEntries: [[String]] = []   // [shortcut, word]
    private var panelView: UIView?
    private var panelButtons: [UIButton] = []
    private var panelActions: [String] = []
    private var emojiScroll: UIScrollView?
    private var draftWord = ""
    private var draftShortcut = ""
    private var settingsField = 0   // 0 word, 1 shortcut
    private var settingsMsg = ""

    private var autoMode = 0   // 0 Alphabet, 1 Shortcut, 2 dono OFF (manual drop)
    private var autoSend: Bool { autoMode == 0 }
    private var autoTitle: String { autoMode == 0 ? "Auto: Alphabet" : (autoMode == 1 ? "Auto: Shortcut" : "Auto: OFF") }
    private var autoColor: UIColor { autoMode == 0 ? UIColor.systemGreen : (autoMode == 1 ? UIColor.systemBlue : UIColor.systemGray) }
    private var alphabetLimit = 1
    private var alphabetCount = 0
    private var keys: [Key] = []
    private var buttons: [UIButton] = []
    private var totalCols: CGFloat = 10
    private let headerH: CGFloat = 24
    private var vibrateLevel = 50
    private var soundLevel = 50
    private var clickPlayers: [AVAudioPlayer] = []
    private var clickIndex = 0
    private var shortcutTimer: Timer?
    private let audioQueue = DispatchQueue(label: "fastkeyboard.click", qos: .userInteractive)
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
    private let suggestH: CGFloat = 0
    private var suggestButtons: [UIButton] = []
    private var suggestWords: [String] = []
    private var pendingSpace = false
    private var deleteTimer: Timer?
    private var deleteDelayTimer: Timer?
    private var cursorMode = false
    private var dropping = false
    private var pendingInserts: [String] = []
    private var cursorStartX: CGFloat = 0
    private var cursorStartY: CGFloat = 0
    private var cursorMoved = 0
    private var cursorMovedY = 0
    private var shared: UserDefaults { UserDefaults(suiteName: "group.com.khawar.fastkeyboard") ?? .standard }
    private var isDark: Bool { traitCollection.userInterfaceStyle != .light }
    private var themeText: UIColor { isDark ? UIColor.white : UIColor.black }
    private var themeShadow: UIColor { isDark ? UIColor.black : UIColor.white }
    private var themeKeyBg: UIColor { isDark ? UIColor(red: 0.13, green: 0.13, blue: 0.14, alpha: 0.90) : UIColor(white: 1, alpha: 0.88) }
    private var themeFunctionBg: UIColor { isDark ? UIColor(red: 0.10, green: 0.10, blue: 0.11, alpha: 0.88) : UIColor(red: 0.78, green: 0.80, blue: 0.84, alpha: 0.92) }
    private var themePanelBg: UIColor { isDark ? UIColor.black.withAlphaComponent(0.35) : UIColor.white.withAlphaComponent(0.62) }
    private func applyTheme() {
        view.backgroundColor = isDark ? UIColor.black : UIColor(red: 0.82, green: 0.84, blue: 0.87, alpha: 1)
        view.viewWithTag(9991)?.backgroundColor = isDark ? UIColor.black.withAlphaComponent(0.35) : UIColor.white.withAlphaComponent(0.58)
        arLabel?.textColor = themeText
        arLabel?.shadowColor = themeShadow
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        applyTheme()
        // Background picture viewWillAppear mein load hoti hai (clipboard
        // sync ke BAAD), taake purani/default pic nayi pic ko overwrite na kare.
        let dim = UIView()
        dim.backgroundColor = isDark ? UIColor.black.withAlphaComponent(0.35) : UIColor.white.withAlphaComponent(0.58)
        dim.tag = 9991
        dim.isUserInteractionEnabled = false
        view.addSubview(dim)
        let lab = UILabel()
        lab.text = "\u{13029}\u{1d400}\u{1d411}\u{1302a}"
        lab.textColor = themeText
        lab.font = UIFont.boldSystemFont(ofSize: 15)
        lab.textAlignment = .center
        lab.shadowColor = themeShadow
        lab.shadowOffset = CGSize(width: 0, height: 1)
        lab.isUserInteractionEnabled = false
        view.addSubview(lab)
        arLabel = lab
        if shared.object(forKey: "auto_mode") != nil { autoMode = min(2, max(0, shared.integer(forKey: "auto_mode"))) }
        else if UserDefaults.standard.object(forKey: "auto_mode") != nil { autoMode = min(2, max(0, UserDefaults.standard.integer(forKey: "auto_mode"))) }
        else {
            let old = shared.object(forKey: "auto_send_enabled") == nil
                ? (UserDefaults.standard.object(forKey: "auto_send_enabled") == nil ? true : UserDefaults.standard.bool(forKey: "auto_send_enabled"))
                : shared.bool(forKey: "auto_send_enabled")
            autoMode = old ? 0 : 1
        }
        unlocked = shared.bool(forKey: "ar_unlocked_v2") || UserDefaults.standard.bool(forKey: "ar_unlocked_v2")
        if let d = shared.data(forKey: "shortcut_dict"),
           let arr = try? JSONDecoder().decode([[String]].self, from: d) { dictEntries = arr }
        else if let d = UserDefaults.standard.data(forKey: "shortcut_dict"),
           let arr = try? JSONDecoder().decode([[String]].self, from: d) { dictEntries = arr; saveDict() }
        vibrateLevel = shared.object(forKey: "vibrate_level") == nil
            ? (UserDefaults.standard.object(forKey: "vibrate_level") == nil ? 50 : UserDefaults.standard.integer(forKey: "vibrate_level"))
            : shared.integer(forKey: "vibrate_level")
        vibrateLevel = min(100, max(0, vibrateLevel))
        soundLevel = shared.object(forKey: "sound_level") == nil
            ? (UserDefaults.standard.object(forKey: "sound_level") == nil ? 50 : UserDefaults.standard.integer(forKey: "sound_level"))
            : shared.integer(forKey: "sound_level")
        soundLevel = min(100, max(0, soundLevel))
        importClipboardSync()
        let savedLimit = UserDefaults.standard.integer(forKey: "alphabet_limit")
        alphabetLimit = savedLimit == 0 ? 1 : min(20, max(1, savedLimit))
        prepareFeedback()
        rebuild()
    }

    private var hapticGen: UIImpactFeedbackGenerator?
    private func applyBg(_ img: UIImage) {
        if let iv = bgView {
            iv.image = img; iv.frame = view.bounds; iv.isHidden = false
        } else {
            let iv = UIImageView(image: img)
            iv.isUserInteractionEnabled = false
            iv.contentMode = .scaleAspectFill; iv.clipsToBounds = true; iv.alpha = 0.85
            iv.frame = view.bounds
            view.insertSubview(iv, at: 0); bgView = iv
        }
        if let dim = view.viewWithTag(9991) { view.bringSubviewToFront(dim) }
        if let lab = arLabel { view.bringSubviewToFront(lab) }
        for b in buttons { view.bringSubviewToFront(b) }
        // Lock pad dim ke upar rahe, warna code buttons touch nahi lete
        if let t = lockTitle { view.bringSubviewToFront(t) }
        if let d = lockDots { view.bringSubviewToFront(d) }
        if let m = lockMsg { view.bringSubviewToFront(m) }
        for b in lockButtons { view.bringSubviewToFront(b) }
        layoutKeys()
    }
    private func importClipboardSync() {
        guard let str = UIPasteboard.general.string, str.hasPrefix("FKDICT1:"),
              let data = Data(base64Encoded: String(str.dropFirst(8))),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if let entries = obj["entries"] as? [[String]] {
            dictEntries = entries; saveDict()
        }
        if let bgB64 = obj["bg"] as? String {
            if bgB64.isEmpty {
                shared.removeObject(forKey: "bg_image_data")
                UserDefaults.standard.removeObject(forKey: "bg_image_data")
                if let data = Data(base64Encoded: BgImage.base64, options: .ignoreUnknownCharacters),
                   let img = UIImage(data: data) { applyBg(img) }
            } else if let bgData = Data(base64Encoded: bgB64), let img = UIImage(data: bgData) {
                shared.set(bgData, forKey: "bg_image_data")
                UserDefaults.standard.set(bgData, forKey: "bg_image_data")
                applyBg(img)
            }
        }
        if let sndNum = obj["sound"] as? NSNumber {
            soundLevel = min(100, max(0, sndNum.intValue))
            shared.set(soundLevel, forKey: "sound_level")
            UserDefaults.standard.set(soundLevel, forKey: "sound_level")
        }
        if let vibNum = obj["vibrate"] as? NSNumber {
            let vib = vibNum.intValue
            vibrateLevel = min(100, max(0, vib))
            shared.set(vibrateLevel, forKey: "vibrate_level")
            UserDefaults.standard.set(vibrateLevel, forKey: "vibrate_level")
        }
    }

    // Extra fast drop: letter pehle, phir newline ALAG next runloop mein, zero timed delay,
    // taake Yalla usay send samjhe, text mein neeche wali line na bane.
    private func sendNewline() {
        let wasUpper = uppercase
        autoCapNext = true; manualLower = false; typedBuffer = ""; alphabetCount = 0
        // Pehla drop mukammal honay tak dusra letter type nahi hoga, queue mein rukega.
        dropping = true
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.textDocumentProxy.insertText("\n")
            self.dropping = false
            if !self.pendingInserts.isEmpty {
                let next = self.pendingInserts.removeFirst()
                self.insert(next)
            }
        }
        // Rebuild nahi: sirf letter titles in-place capital karo, drop tez rahega.
        if !capsLock && uppercase != wasUpper && mode == 0 { refreshLetterCase() }
    }
    private func refreshLetterCase() {
        for i in keys.indices where i < buttons.count {
            let a = keys[i].action
            guard a.count == 1, a.rangeOfCharacter(from: CharacterSet.letters) != nil else { continue }
            let t = uppercase ? a.uppercased() : a.lowercased()
            keys[i].title = t; keys[i].action = t
            buttons[i].setTitle(t, for: .normal)
        }
    }
    private func startDeleteRepeat() {
        stopDeleteRepeat()
        deleteDelayTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                guard let self = self else { return }
                self.textDocumentProxy.deleteBackward()
                if !self.typedBuffer.isEmpty { self.typedBuffer.removeLast() }
                self.checkAutoCap()
            }
        }
    }
    private func stopDeleteRepeat() {
        deleteTimer?.invalidate(); deleteTimer = nil
        deleteDelayTimer?.invalidate(); deleteDelayTimer = nil
        let wasUpper = uppercase
        checkAutoCap()
        if unlocked && uppercase != wasUpper && mode == 0 { rebuild() }
    }
    // Feedback typing ke raaste se bilkul bahir: pehle letter + drop,
    // phir sound background queue par aur vibrate async. Player aur
    // haptic pehle se tayyar rehte hain, pehli key par bhi delay nahi.
    private func prepareFeedback() {
        if vibrateLevel > 0 {
            if hapticGen == nil {
                hapticGen = UIImpactFeedbackGenerator(style: vibrateLevel < 34 ? .medium : .heavy)
            }
            hapticGen?.prepare()
        }
        guard soundLevel > 0, clickPlayers.isEmpty else { return }
        // Keyboard extension mein sound ke liye audio session lazmi hai,
        // warna player chup chaap kuch nahi bajata.
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        do {
            // iPhone keyboard jaisi choti si "tick": bohat short noise
            // burst + halki si body tone, tez decay. Lambi sine beep nahi.
            let rate = 44100, frames = 1100
            var data = Data()
            func le32(_ v: UInt32) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 4)) }
            func le16(_ v: UInt16) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 2)) }
            data.append("RIFF".data(using: .ascii)!); le32(UInt32(36 + frames * 2))
            data.append("WAVEfmt ".data(using: .ascii)!); le32(16); le16(1); le16(1)
            le32(UInt32(rate)); le32(UInt32(rate * 2)); le16(2); le16(16)
            data.append("data".data(using: .ascii)!); le32(UInt32(frames * 2))
            var seed: UInt32 = 22222
            var prev = 0.0
            for i in 0..<frames {
                let t = Double(i) / Double(rate)
                seed = seed &* 1664525 &+ 1013904223
                let noise = Double(Int32(bitPattern: seed)) / Double(Int32.max)
                let hp = noise - prev * 0.72   // high-pass: sirf tick wali hiss
                prev = noise
                let env = exp(-t * 260)
                let body = sin(2 * Double.pi * 950 * t) * exp(-t * 200) * 0.4
                let v = Int16(max(-1, min(1, hp * env * 0.8 + body)) * 26000)
                le16(UInt16(bitPattern: v))
            }
            // 4 players ka pool: har key par alag player, reset ka wait nahi,
            // sound instant bajta hai tez typing par bhi.
            for _ in 0..<4 {
                if let pl = try? AVAudioPlayer(data: data) {
                    pl.prepareToPlay(); clickPlayers.append(pl)
                }
            }
        }
    }
    private func keyFeedback(_ text: String, vibrateOnly: Bool = false) {
        guard text.count == 1 else { return }
        // Feedback typing ko roke baghair: async queue par, insert/drop
        // pehle ho jata hai, sound/vibrate usi pal peeche se instant.
        let vib = vibrateLevel, snd = soundLevel
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if vib > 0 {
                // Keyboard extension mein impact generator aksar chup rehta
                // hai; system haptic (1519 halka / 1520 tez) har haal mein
                // mehsoos hota hai. Dono saath, mazboot vibrate.
                AudioServicesPlaySystemSound(vib < 34 ? 1519 : 1520)
                if self.hapticGen == nil { self.hapticGen = UIImpactFeedbackGenerator(style: .heavy) }
                self.hapticGen?.impactOccurred(intensity: 0.3 + 0.7 * CGFloat(vib) / 100.0)
                self.hapticGen?.prepare()
            }
            if snd > 0 && !vibrateOnly {
                if self.clickPlayers.isEmpty { self.prepareFeedback() }
                if !self.clickPlayers.isEmpty {
                    let player = self.clickPlayers[self.clickIndex % self.clickPlayers.count]
                    self.clickIndex += 1
                    player.volume = Float(sqrt(Double(snd) / 100.0))
                    player.play()
                }
            }
        }
    }

    private func loadBackground() {
        let custom = shared.data(forKey: "bg_image_data") ?? UserDefaults.standard.data(forKey: "bg_image_data")
        let data = custom ?? Data(base64Encoded: BgImage.base64, options: .ignoreUnknownCharacters)
        guard let data = data, data.count > 0, let img = UIImage(data: data) else { return }
        applyBg(img)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Pehle saved levels, phir clipboard sync (app ki taaza values jeetengi)
        if let v = shared.object(forKey: "vibrate_level") as? NSNumber { vibrateLevel = min(100, max(0, v.intValue)) }
        if let v = shared.object(forKey: "sound_level") as? NSNumber { soundLevel = min(100, max(0, v.intValue)) }
        importClipboardSync()
        loadBackground()
        if let d = shared.data(forKey: "shortcut_dict"),
           let arr = try? JSONDecoder().decode([[String]].self, from: d) { dictEntries = arr }
        // Dobara likhna shuru: pehla letter hamesha capital
        if !capsLock { shiftOnce = false; autoCapNext = true; manualLower = false }
        checkAutoCap()
        prepareFeedback()
        if unlocked { rebuild() }
        applyTheme()
        if !heightSet {
            heightSet = true
            let hc = view.heightAnchor.constraint(equalToConstant: 620)
            hc.priority = UILayoutPriority(999)
            hc.isActive = true
        }
    }

    // MARK: - Key definitions

    private func rebuild() {
        stopDeleteRepeat()
        hidePreview()
        for b in buttons { b.removeFromSuperview() }
        buttons = []
        keys = []
        for b in lockButtons { b.removeFromSuperview() }
        lockButtons = []; lockActions = []
        lockTitle?.removeFromSuperview(); lockTitle = nil
        lockDots?.removeFromSuperview(); lockDots = nil
        lockMsg?.removeFromSuperview(); lockMsg = nil
        panelView?.removeFromSuperview(); panelView = nil
        panelButtons = []; panelActions = []; emojiScroll = nil
        for b in suggestButtons { b.removeFromSuperview() }
        suggestButtons = []; suggestWords = []
        if !unlocked { buildLock(); return }

        // Header: globe + alphabet limit selector + Auto-Send toggle
        keys.append(Key(title: "\u{2699}\u{fe0f}", action: "SETTINGS", col: 0, row: -1, colSpan: 1.0, function: true, fontSize: 13))
        keys.append(Key(title: "-", action: "LIMIT_MINUS", col: 1.1, row: -1, colSpan: 0.7, function: true, fontSize: 14))
        keys.append(Key(title: "Limit: \(alphabetLimit)", action: "LIMIT_PLUS", col: 1.9, row: -1, colSpan: 1.9, function: true, fontSize: 11))
        keys.append(Key(title: "+", action: "LIMIT_PLUS", col: 3.9, row: -1, colSpan: 0.7, function: true, fontSize: 14))
        keys.append(Key(title: autoTitle,
                        action: "TOGGLE", col: 4.7, row: -1, colSpan: 2.6, function: true, fontSize: 10))

        if mode == 3 || mode == 4 {
            // header keys only; panel built after header buttons
        } else if mode == 0 {
            totalCols = 10
            let rows = ["QWERTYUIOP", "ASDFGHJKL"]
            for (r, rowStr) in rows.enumerated() {
                // A/L ke sath khali jagah bhi alphabet keys se cover: row pura width
                let span = 10.0 / CGFloat(rowStr.count)
                for (i, ch) in rowStr.enumerated() {
                    let letter = String(ch)
                    keys.append(Key(title: uppercase ? letter : letter.lowercased(),
                                    action: uppercase ? letter : letter.lowercased(),
                                    col: CGFloat(i) * span, row: CGFloat(r), colSpan: span))
                }
            }
            keys.append(Key(title: capsLock ? "\u{21ea}" : "\u{21e7}", action: "SHIFT", col: 0, row: 2, colSpan: 1.3, function: true, fontSize: 20))
            let zSpan = (10.0 - 2.6) / 7.0
            for (i, ch) in "ZXCVBNM".enumerated() {
                let letter = String(ch)
                keys.append(Key(title: uppercase ? letter : letter.lowercased(),
                                action: uppercase ? letter : letter.lowercased(),
                                col: 1.3 + CGFloat(i) * zSpan, row: 2, colSpan: zSpan))
            }
            keys.append(Key(title: "\u{232b}", action: "DEL", col: 8.7, row: 2, colSpan: 1.3, function: true, fontSize: 20))
            keys.append(Key(title: "123", action: "NUM", col: 0, row: 3, colSpan: 1.1, function: true, fontSize: 15))
            keys.append(Key(title: "\u{263a}\u{fe0e}", action: "EMOJI", col: 1.2, row: 3, colSpan: 0.8, function: true, fontSize: 22))
            keys.append(Key(title: "#$", action: "SYM", col: 2.1, row: 3, colSpan: 0.8, function: true, fontSize: 13))
            keys.append(Key(title: ".,:", action: "PUNCT", col: 3.0, row: 3, colSpan: 0.8, function: true, fontSize: 13))
            keys.append(Key(title: "space", action: "SPACE", col: 3.9, row: 3, colSpan: 3.6, fontSize: 15))
            keys.append(Key(title: "\u{23ce}", action: "RET", col: 7.6, row: 3, colSpan: 2.4, function: true, fontSize: 32))
        } else if mode == 1 {
            totalCols = 5
            // More khatam: send button row1 se row3 tak tall/bara
            let grid: [[String]] = [["PLUSSYM", "1", "2", "3", "DEL"],
                   ["SYM", "4", "5", "6", "RET"],
                   ["EMOJI", "7", "8", "9", ""],
                   ["ABC", ".,:", "0", "Space", ""]]
            for (r, rowArr) in grid.enumerated() {
                for (c, title) in rowArr.enumerated() {
                    if title.isEmpty { continue }
                    var action = title
                    var label = title
                    var function = false
                    var font: CGFloat = 38
                    switch title {
                    case "DEL": label = "\u{232b}"; function = true; font = 20
                    case "RET": label = "\u{23ce}"; function = true; font = 40
                    case "EMOJI": label = "\u{263a}\u{fe0e}"; function = true; font = 24
                    case "PLUSSYM": action = "+"; label = "+"; font = 24
                    case "ABC": function = true; font = 14
                    case "SYM": label = "#$"; function = true; font = 16
                    case "Space": action = "SPACE"; font = 13
                    case ".,:": action = "PUNCT"; font = 22
                    default: break
                    }
                    var key = Key(title: label, action: action, col: CGFloat(c), row: CGFloat(r),
                                  function: function, fontSize: font)
                    if title == "RET" { key.rowSpan = 3 }
                    keys.append(key)
                }
            }
        } else {
            // Special pages: exact chars, 10 columns, no overlap
            totalCols = 10
            let page1 = ["-","/",":",";","(",")","$","&","@","\"",".",",","?","!","'"]
            let page2 = ["[","]","{","}","#","%","^","*","+","=","_","\\","|","~","<",">","\u{20ac}","\u{00a3}","\u{00a5}","\u{2022}",".",",","?","!","'"]
            let chars = mode == 2 ? page1 : page2
            for (i, title) in chars.enumerated() {
                keys.append(Key(title: title, action: title, col: CGFloat(i % 10), row: CGFloat(i / 10), fontSize: 26))
            }
            let lastRow = CGFloat((chars.count - 1) / 10)
            keys.append(Key(title: "\u{232b}", action: "DEL", col: 7.6, row: lastRow, colSpan: 2.4, function: true, fontSize: 20))
            keys.append(Key(title: "ABC", action: "ABC", col: 0, row: 3, colSpan: 1.1, function: true, fontSize: 15))
            keys.append(Key(title: "\u{263a}\u{fe0e}", action: "EMOJI", col: 1.2, row: 3, colSpan: 0.8, function: true, fontSize: 22))
            keys.append(Key(title: "#$", action: "SYM", col: 2.1, row: 3, colSpan: 0.8, function: true, fontSize: 13))
            keys.append(Key(title: "space", action: "SPACE", col: 3.0, row: 3, colSpan: 4.5, fontSize: 15))
            keys.append(Key(title: "\u{23ce}", action: "RET", col: 7.6, row: 3, colSpan: 2.4, function: true, fontSize: 32))
        }
        for key in keys {
            let b = UIButton(type: .custom)
            b.setTitle(key.title, for: .normal)
            b.setTitleColor(key.action == "RET" ? UIColor.white : key.action == "TOGGLE"
                ? autoColor
                : (key.action.hasPrefix("LIMIT") ? (isDark ? UIColor.systemYellow : UIColor.systemOrange) : themeText),
                for: .normal)
            b.titleLabel?.font = UIFont.boldSystemFont(ofSize: key.fontSize)
            b.titleLabel?.shadowColor = themeShadow
            b.titleLabel?.shadowOffset = CGSize(width: 0, height: 1)
            b.backgroundColor = key.action == "RET"
                ? UIColor(red: 0.05, green: 0.45, blue: 0.95, alpha: 0.95)
                : (key.function ? themeFunctionBg : themeKeyBg)
            b.layer.cornerRadius = 9
            b.tag = buttons.count
            // Ungli lagte hi drop — touch-up ka wait nahi, zero delay.
            b.addTarget(self, action: #selector(keyDown(_:)), for: .touchDown)
            b.addTarget(self, action: #selector(keyUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
            if key.action == "SPACE" {
                // Normal daba kar drag: cursor aage/peeche, 2 second hold nahi.
                let pan = UIPanGestureRecognizer(target: self, action: #selector(spacePan(_:)))
                pan.maximumNumberOfTouches = 1
                b.addGestureRecognizer(pan)
            }
            view.addSubview(b)
            buttons.append(b)
        }
        if mode == 3 { buildEmojiPanel() }
        layoutKeys()
    }

    private func panelButton(_ title: String, _ action: String, font: CGFloat = 16,
                             bg: UIColor? = nil,
                             color: UIColor? = nil) -> UIButton {
        let b = UIButton(type: .custom)
        b.setTitle(title, for: .normal)
        b.setTitleColor(color ?? themeText, for: .normal)
        b.titleLabel?.font = UIFont.boldSystemFont(ofSize: font)
        b.titleLabel?.adjustsFontSizeToFitWidth = true
        b.titleLabel?.minimumScaleFactor = 0.5
        b.backgroundColor = bg ?? themeKeyBg
        b.layer.cornerRadius = 9
        b.tag = panelActions.count
        b.addTarget(self, action: #selector(panelDown(_:)), for: .touchDown)
        panelActions.append(action)
        panelButtons.append(b)
        return b
    }

    private func buildEmojiPanel() {
        let panel = UIView(); panel.backgroundColor = themePanelBg
        view.addSubview(panel); panelView = panel
        let abc = panelButton("ABC", "ABC", font: 16)
        panel.addSubview(abc)
        let globe = panelButton("#$", "SYM", font: 16)
        panel.addSubview(globe)
        let del = panelButton("\u{232b}", "DEL", font: 18)
        panel.addSubview(del)
        let scroll = UIScrollView()
        scroll.showsVerticalScrollIndicator = true
        panel.addSubview(scroll); emojiScroll = scroll
        let groups: [(String, String)] = [
            ("Smileys", "\u{1f600}\u{1f601}\u{1f602}\u{1f923}\u{1f603}\u{1f604}\u{1f605}\u{1f606}\u{1f609}\u{1f60a}\u{1f60b}\u{1f60e}\u{1f60d}\u{1f618}\u{1f970}\u{1f61a}\u{1f642}\u{1f643}\u{1f609}\u{1f60c}\u{1f634}\u{1f62a}\u{1f924}\u{1f62d}\u{1f62b}\u{1f62e}\u{1f631}\u{1f628}\u{1f630}\u{1f625}\u{1f622}\u{1f62d}\u{1f624}\u{1f621}\u{1f92c}\u{1f608}\u{1f47f}\u{1f480}\u{1f4a9}\u{1f921}\u{1f479}\u{1f47a}\u{1f916}\u{1f383}\u{1f63a}\u{1f638}\u{1f639}\u{1f63b}\u{1f63c}\u{1f63d}\u{1f63f}\u{1f640}"),
            ("Gestures", "\u{1f44d}\u{1f44e}\u{1f44a}\u{270a}\u{1f91b}\u{1f91c}\u{1f91e}\u{270c}\u{1f918}\u{1f44c}\u{1f90f}\u{1f90c}\u{1f448}\u{1f449}\u{1f446}\u{1f447}\u{261d}\u{270b}\u{1f91a}\u{1f590}\u{1f596}\u{1f44b}\u{1f919}\u{1f4aa}\u{1f64f}\u{1f44f}\u{1f64c}\u{1f450}\u{1f932}\u{1f91d}\u{1f64b}\u{1f926}\u{1f937}\u{1f9d1}\u{1f476}\u{1f466}\u{1f467}\u{1f468}\u{1f469}\u{1f474}\u{1f475}"),
            ("Hearts", "\u{2764}\u{1f9e1}\u{1f49b}\u{1f49a}\u{1f499}\u{1f49c}\u{1f5a4}\u{1f90d}\u{1f90e}\u{1f494}\u{1f495}\u{1f49e}\u{1f493}\u{1f497}\u{1f496}\u{1f498}\u{1f49d}\u{1f49f}\u{1f525}\u{2728}\u{2b50}\u{1f31f}\u{1f4ab}\u{1f389}\u{1f38a}\u{1f388}\u{1f381}\u{1f3c6}\u{1f947}\u{1f948}\u{1f949}\u{1f451}\u{1f48e}\u{1f4b0}\u{1f4b8}"),
            ("Animals", "\u{1f436}\u{1f431}\u{1f42d}\u{1f439}\u{1f430}\u{1f98a}\u{1f43b}\u{1f43c}\u{1f428}\u{1f42f}\u{1f981}\u{1f42e}\u{1f437}\u{1f438}\u{1f435}\u{1f414}\u{1f427}\u{1f426}\u{1f986}\u{1f985}\u{1f989}\u{1f987}\u{1f43a}\u{1f434}\u{1f984}\u{1f41d}\u{1f41b}\u{1f98b}\u{1f40c}\u{1f41e}\u{1f41c}\u{1f577}\u{1f982}\u{1f40d}\u{1f422}\u{1f419}\u{1f991}\u{1f990}\u{1f99e}\u{1f980}\u{1f421}\u{1f420}\u{1f41f}\u{1f42c}\u{1f433}\u{1f40b}\u{1f988}"),
            ("Food", "\u{1f34e}\u{1f34f}\u{1f350}\u{1f34a}\u{1f34b}\u{1f34c}\u{1f349}\u{1f347}\u{1f353}\u{1f348}\u{1f352}\u{1f351}\u{1f96d}\u{1f34d}\u{1f965}\u{1f95d}\u{1f345}\u{1f346}\u{1f951}\u{1f966}\u{1f96c}\u{1f952}\u{1f336}\u{1f33d}\u{1f955}\u{1f954}\u{1f360}\u{1f950}\u{1f35e}\u{1f956}\u{1f968}\u{1f95e}\u{1f9c0}\u{1f356}\u{1f357}\u{1f969}\u{1f953}\u{1f354}\u{1f35f}\u{1f355}\u{1f32d}\u{1f96a}\u{1f32e}\u{1f32f}\u{1f957}\u{1f372}\u{1f35c}\u{1f35d}\u{1f363}\u{1f371}\u{1f964}\u{2615}\u{1f375}\u{1f37a}\u{1f37b}\u{1f942}\u{1f377}\u{1f943}\u{1f382}\u{1f370}\u{1f9c1}\u{1f36b}\u{1f36c}\u{1f36d}"),
            ("Travel", "\u{1f697}\u{1f695}\u{1f699}\u{1f68c}\u{1f68e}\u{1f3ce}\u{1f693}\u{1f691}\u{1f692}\u{1f690}\u{1f69a}\u{1f69b}\u{1f69c}\u{1f6b2}\u{1f6f5}\u{1f3cd}\u{1f6a8}\u{2708}\u{1f6eb}\u{1f6ec}\u{1f680}\u{1f6f8}\u{1f681}\u{26f5}\u{1f6a4}\u{1f6a2}\u{2693}\u{1f3d6}\u{1f3dd}\u{1f3d5}\u{1f30d}\u{1f30e}\u{1f30f}\u{1f5fa}\u{1f9ed}\u{1f3d4}\u{26f0}\u{1f3d9}\u{1f305}\u{1f307}\u{1f303}\u{1f309}"),
            ("Objects", "\u{231a}\u{1f4f1}\u{1f4bb}\u{2328}\u{1f5a5}\u{1f5a8}\u{1f4f7}\u{1f4f8}\u{1f4f9}\u{1f3a5}\u{1f4fa}\u{1f4fb}\u{1f3a7}\u{1f3a4}\u{1f3bc}\u{1f3b9}\u{1f941}\u{1f3b8}\u{1f3ba}\u{1f3bb}\u{1f3b2}\u{265f}\u{1f3af}\u{1f3b3}\u{1f3ae}\u{1f579}\u{1f4a1}\u{1f526}\u{1f56f}\u{1f4da}\u{1f4d6}\u{1f4dd}\u{270f}\u{1f58a}\u{1f4cc}\u{2702}\u{1f511}\u{1f512}\u{1f513}\u{1f528}\u{2692}\u{2699}\u{1f9f2}\u{1f52b}\u{1f4a3}\u{1f52a}\u{1f6e1}\u{1f6ac}\u{26b0}\u{1f6bd}\u{1f6bf}\u{1f6c1}"),
            ("Flags", "\u{1f1f5}\u{1f1f0}\u{1f1f8}\u{1f1e6}\u{1f1e6}\u{1f1ea}\u{1f1ee}\u{1f1f3}\u{1f1e7}\u{1f1e9}\u{1f1ec}\u{1f1e7}\u{1f1fa}\u{1f1f8}\u{1f1e8}\u{1f1e6}\u{1f1e6}\u{1f1fa}\u{1f1e9}\u{1f1ea}\u{1f1eb}\u{1f1f7}\u{1f1ee}\u{1f1f9}\u{1f1ea}\u{1f1f8}\u{1f1f9}\u{1f1f7}\u{1f1ea}\u{1f1ec}\u{1f1ee}\u{1f1f6}\u{1f1ee}\u{1f1f7}\u{1f1e6}\u{1f1eb}\u{1f1e8}\u{1f1f3}\u{1f1ef}\u{1f1f5}\u{1f1f0}\u{1f1f7}\u{1f1ee}\u{1f1e9}\u{1f1f2}\u{1f1fe}\u{1f1f8}\u{1f1ec}\u{1f1f9}\u{1f1ed}\u{1f1fb}\u{1f1f3}\u{1f1f5}\u{1f1ed}\u{1f1f1}\u{1f1f0}\u{1f1f3}\u{1f1f5}\u{1f1f6}\u{1f1e6}\u{1f1f0}\u{1f1fc}\u{1f1f4}\u{1f1f2}\u{1f1e7}\u{1f1ed}\u{1f1ef}\u{1f1f4}\u{1f1f1}\u{1f1e7}\u{1f1f8}\u{1f1fe}\u{1f1fe}\u{1f1ea}\u{1f1f5}\u{1f1f8}\u{1f1f2}\u{1f1e6}\u{1f1e9}\u{1f1ff}\u{1f1f9}\u{1f1f3}\u{1f1f1}\u{1f1fe}\u{1f1f8}\u{1f1e9}\u{1f1f3}\u{1f1ec}\u{1f1ff}\u{1f1e6}\u{1f1f0}\u{1f1ea}\u{1f1e7}\u{1f1f7}\u{1f1f2}\u{1f1fd}\u{1f1e6}\u{1f1f7}\u{1f1f7}\u{1f1fa}\u{1f1fa}\u{1f1e6}\u{1f1f3}\u{1f1f1}\u{1f1e7}\u{1f1ea}\u{1f1e8}\u{1f1ed}\u{1f1e6}\u{1f1f9}\u{1f1f8}\u{1f1ea}\u{1f1f3}\u{1f1f4}\u{1f1e9}\u{1f1f0}\u{1f1eb}\u{1f1ee}\u{1f1f5}\u{1f1f1}\u{1f1f5}\u{1f1f9}\u{1f1ec}\u{1f1f7}\u{1f1ee}\u{1f1ea}\u{1f1f3}\u{1f1ff}"),
            ("Symbols", "\u{2764}\u{1f494}\u{1f4a2}\u{1f4a5}\u{1f4ab}\u{1f4a6}\u{1f4a8}\u{1f573}\u{1f4a3}\u{1f4ac}\u{1f441}\u{1f5e8}\u{1f5ef}\u{1f4ad}\u{1f4a4}\u{2660}\u{2663}\u{2665}\u{2666}\u{1f0cf}\u{1f004}\u{1f550}\u{1f551}\u{1f552}\u{1f553}\u{1f554}\u{1f555}\u{1f556}\u{1f557}\u{1f558}\u{1f559}\u{1f55a}\u{1f55b}\u{267f}\u{267e}\u{2695}\u{2622}\u{2623}\u{2626}\u{271d}\u{262a}\u{1f6d0}\u{26ce}\u{2648}\u{2649}\u{264a}\u{264b}\u{264c}\u{264d}\u{264e}\u{264f}\u{2650}\u{2651}\u{2652}\u{2653}\u{1f194}\u{269b}\u{1f251}\u{2622}\u{1f4f4}\u{1f4f3}\u{1f250}\u{1f251}\u{3299}\u{3297}\u{1f234}\u{1f235}\u{1f236}\u{1f237}\u{1f238}\u{1f239}\u{1f23a}\u{1f250}\u{1f251}\u{1f232}\u{1f233}\u{1f234}\u{1f235}\u{1f236}\u{1f237}\u{1f238}\u{1f239}\u{1f23a}\u{1f250}\u{1f251}\u{3299}\u{3297}\u{1f201}\u{1f202}\u{1f21a}\u{1f22f}\u{1f232}\u{1f233}\u{1f234}\u{1f235}\u{1f236}\u{1f237}\u{1f238}\u{1f239}\u{1f23a}\u{1f250}\u{1f251}\u{3299}\u{3297}")
        ]
        for (name, emojis) in groups {
            let lab = UILabel()
            lab.text = name; lab.textColor = themeText
            lab.font = UIFont.boldSystemFont(ofSize: 12)
            lab.tag = 7000
            scroll.addSubview(lab)
            for ch in emojis {
                let e = String(ch)
                let b = panelButton(e, "EMOJI_INSERT:" + e, font: 28,
                                    bg: UIColor.clear)
                scroll.addSubview(b)
            }
        }
    }

    private func saveDict() {
        if let d = try? JSONEncoder().encode(dictEntries) {
            shared.set(d, forKey: "shortcut_dict")
            UserDefaults.standard.set(d, forKey: "shortcut_dict")
        }
    }
    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        let wasUpper = uppercase
        checkAutoCap()
        // Cursor drag ke darmiyan rebuild hua to drag toot jata hai aur
        // cursor wahan nahi rukta jahan user chorta hai.
        if unlocked && !cursorMode && uppercase != wasUpper && mode == 0 { refreshLetterCase() }
    }
    private func checkAutoCap() {
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let trimmed = before.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.hasSuffix(".") || trimmed.hasSuffix("!") || trimmed.hasSuffix("?") {
            // Double space dabane se bhi capital small nahi hoga.
            if !capsLock && !shiftOnce && !manualLower { autoCapNext = true }
        } else if before.hasSuffix(" ") && !before.hasSuffix("  ") {
            // Ek space ke baad dusra word small rahega, capital nahi.
            // Double space par maujooda capital state change nahi hogi.
            if !capsLock && !shiftOnce { autoCapNext = false }
        }
    }
    private func buildSuggestions() {
        let common = ["Pakistan","Assalamualaikum","Shukriya","Inshallah","Mashallah","Alhamdulillah","Bhai","Yaar","Theek","Acha","Kya","Hai","Nahi","Haan","Please","Thanks","Welcome","Good","Love","King"]
        var out: [String] = []
        let buf = typedBuffer.lowercased()
        for e in dictEntries {
            if buf.isEmpty || e[1].lowercased().hasPrefix(buf) || e[0].lowercased().hasPrefix(buf) {
                if !out.contains(e[1]) { out.append(e[1]) }
            }
        }
        for w in common {
            if buf.isEmpty || w.lowercased().hasPrefix(buf) {
                if !out.contains(w) { out.append(w) }
            }
        }
        suggestWords = Array(out.prefix(3))
        for (i, w) in suggestWords.enumerated() {
            let b = UIButton(type: .custom)
            b.setTitle(w, for: .normal); b.setTitleColor(themeText, for: .normal)
            b.titleLabel?.font = UIFont.boldSystemFont(ofSize: 17)
            b.titleLabel?.adjustsFontSizeToFitWidth = true; b.titleLabel?.minimumScaleFactor = 0.6
            b.backgroundColor = themeKeyBg
            b.layer.cornerRadius = 9; b.tag = i
            b.addTarget(self, action: #selector(suggestDown(_:)), for: .touchDown)
            view.addSubview(b); suggestButtons.append(b)
        }
    }
    @objc private func suggestDown(_ sender: UIButton) {
        guard sender.tag >= 0, sender.tag < suggestWords.count else { return }
        let w = suggestWords[sender.tag]
        for _ in 0..<typedBuffer.count { textDocumentProxy.deleteBackward() }
        textDocumentProxy.insertText(w)
        typedBuffer = ""; alphabetCount = 0; shiftOnce = false; autoCapNext = true
        if autoSend { sendNewline() } else { textDocumentProxy.insertText(" ") }
        rebuild()
    }

    private func buildSettingsPanel() {
        let panel = UIView(); panel.backgroundColor = themePanelBg
        view.addSubview(panel); panelView = panel
        let title = UILabel()
        title.text = settingsMsg.isEmpty ? "Dictionary  (shortcut type karo, word auto drop)" : settingsMsg
        title.textColor = isDark ? UIColor.systemYellow : UIColor.systemOrange
        title.font = UIFont.boldSystemFont(ofSize: 15)
        title.textAlignment = .center; title.tag = 7001
        title.adjustsFontSizeToFitWidth = true; title.minimumScaleFactor = 0.6
        panel.addSubview(title)
        let wordBtn = panelButton("Word: " + (draftWord.isEmpty ? "____" : draftWord), "FIELD:0", font: 17,
            bg: settingsField == 0 ? UIColor(red: 0.05, green: 0.45, blue: 0.95, alpha: 0.95)
                                   : UIColor(red: 0.13, green: 0.13, blue: 0.14, alpha: 0.92))
        panel.addSubview(wordBtn)
        let scBtn = panelButton("Shortcut: " + (draftShortcut.isEmpty ? "____" : draftShortcut), "FIELD:1", font: 17,
            bg: settingsField == 1 ? UIColor(red: 0.05, green: 0.45, blue: 0.95, alpha: 0.95)
                                   : UIColor(red: 0.13, green: 0.13, blue: 0.14, alpha: 0.92))
        panel.addSubview(scBtn)
        let add = panelButton("Add +", "DICT_ADD", font: 17,
            bg: UIColor(red: 0.05, green: 0.55, blue: 0.25, alpha: 0.95))
        panel.addSubview(add)
        let abc = panelButton("ABC", "ABC", font: 15)
        panel.addSubview(abc)
        let globe = panelButton("\u{1f310}", "GLOBE", font: 15)
        panel.addSubview(globe)
        // saved list (max 3 visible rows, tap X delete)
        for (i, e) in dictEntries.prefix(2).enumerated() {
            let lab = UILabel()
            lab.text = "\(e[0])  \u{2192}  \(e[1])"
            lab.textColor = themeText
            lab.font = UIFont.boldSystemFont(ofSize: 13)
            lab.tag = 7100 + i
            panel.addSubview(lab)
            let del = panelButton("\u{2715}", "DICT_DEL:\(i)", font: 13,
                bg: UIColor(red: 0.6, green: 0.1, blue: 0.1, alpha: 0.9))
            panel.addSubview(del)
        }
        // mini typing rows for fields
        let rows = ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]
        for rowStr in rows {
            for ch in rowStr {
                let letter = String(ch)
                let b = panelButton(settingsField == 1 ? letter : letter,
                                    "TYPE:" + letter, font: 21)
                panel.addSubview(b)
            }
        }
        let space = panelButton("space", "TYPE: ", font: 13)
        panel.addSubview(space)
        let del = panelButton("\u{232b}", "TYPE_DEL", font: 16)
        panel.addSubview(del)
    }

    @objc private func panelDown(_ sender: UIButton) {
        guard sender.tag >= 0, sender.tag < panelActions.count else { return }
        let a = panelActions[sender.tag]
        if a.hasPrefix("EMOJI_INSERT:") {
            textDocumentProxy.insertText(String(a.dropFirst("EMOJI_INSERT:".count)))
            return
        }
        switch a {
        case "ABC": mode = 0; rebuild()
        case "SYM": mode = 2; rebuild()
        case "GLOBE": advanceToNextInputMode()
        case "DEL": textDocumentProxy.deleteBackward()
        case "FIELD:0": settingsField = 0; rebuild()
        case "FIELD:1": settingsField = 1; rebuild()
        case "TYPE_DEL":
            if settingsField == 0 { if !draftWord.isEmpty { draftWord.removeLast() } }
            else { if !draftShortcut.isEmpty { draftShortcut.removeLast() } }
            rebuild()
        case "DICT_ADD":
            let w = draftWord.trimmingCharacters(in: .whitespaces)
            let sc = draftShortcut.trimmingCharacters(in: .whitespaces)
            if w.isEmpty || sc.count < 2 {
                settingsMsg = "Word aur 2+ letter shortcut likho"
            } else {
                dictEntries.removeAll { $0[0].lowercased() == sc.lowercased() }
                dictEntries.insert([sc, w], at: 0)
                saveDict()
                settingsMsg = "Add ho gaya: \(sc) \u{2192} \(w)"
                draftWord = ""; draftShortcut = ""
            }
            rebuild()
        default:
            if a.hasPrefix("TYPE:") {
                let ch = String(a.dropFirst(5))
                if settingsField == 0 {
                    // word: pehla capital, baqi small (space ke baad capital)
                    if ch == " " { draftWord += " " }
                    else if draftWord.isEmpty || draftWord.hasSuffix(" ") { draftWord += ch.uppercased() }
                    else { draftWord += ch.lowercased() }
                } else if ch != " " {
                    draftShortcut += draftShortcut.isEmpty ? ch.uppercased() : ch.lowercased()
                }
                rebuild()
            } else if a.hasPrefix("DICT_DEL:") {
                if let i = Int(a.dropFirst(9)), i < dictEntries.count {
                    dictEntries.remove(at: i); saveDict()
                }
                rebuild()
            }
        }
    }

    private func buildLock() {
        let title = UILabel()
        title.text = "Code daalo"
        title.textColor = themeText
        title.font = UIFont.boldSystemFont(ofSize: 16)
        title.textAlignment = .center
        title.shadowColor = themeShadow; title.shadowOffset = CGSize(width: 0, height: 1)
        view.addSubview(title); lockTitle = title
        let dots = UILabel()
        dots.textColor = themeText
        dots.font = UIFont.boldSystemFont(ofSize: 20)
        dots.textAlignment = .center
        dots.shadowColor = themeShadow; dots.shadowOffset = CGSize(width: 0, height: 1)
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
            b.setTitleColor(themeText, for: .normal)
            b.titleLabel?.font = UIFont.boldSystemFont(ofSize: 34)
            b.titleLabel?.adjustsFontSizeToFitWidth = true
            b.titleLabel?.minimumScaleFactor = 0.5
            b.titleLabel?.textAlignment = .center
            b.contentHorizontalAlignment = .center
            b.contentVerticalAlignment = .center
            b.clipsToBounds = true
            b.backgroundColor = themeFunctionBg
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
        for i in 0..<8 {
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
                shared.set(true, forKey: "ar_unlocked_v2"); UserDefaults.standard.set(true, forKey: "ar_unlocked_v2")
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

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopDeleteRepeat()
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
        if unlocked && !suggestButtons.isEmpty {
            let sw = w / CGFloat(max(1, suggestButtons.count))
            for (i, b) in suggestButtons.enumerated() {
                b.frame = CGRect(x: CGFloat(i) * sw + 3, y: headerH + 2, width: sw - 6, height: suggestH - 4)
            }
        }
        if !unlocked {
            // Height-adaptive: iOS may grant less than the requested 445,
            // so every element scales from the ACTUAL height. Compact
            // title/dots leave maximum room for the 3x4 pad, and the
            // digit font is derived from cell height so glyphs can
            // never overflow their key and stack over other rows.
            let compact = h < 380
            let titleH: CGFloat = compact ? 16 : 20
            let dotsH: CGFloat = compact ? 18 : 24
            let msgH: CGFloat = compact ? 14 : 16
            lockTitle?.font = UIFont.boldSystemFont(ofSize: compact ? 14 : 16)
            lockDots?.font = UIFont.boldSystemFont(ofSize: compact ? 16 : 20)
            lockTitle?.frame = CGRect(x: 0, y: headerH, width: w, height: titleH)
            lockDots?.frame = CGRect(x: 0, y: headerH + titleH, width: w, height: dotsH)
            lockMsg?.frame = CGRect(x: 0, y: headerH + titleH + dotsH, width: w, height: msgH)
            let gapL: CGFloat = 6
            let padTop = headerH + titleH + dotsH + msgH + 4
            let padBottom = h - 6
            let cellWL = max(10, (w - gapL * 4) / 3)
            let cellHL = max(10, (padBottom - padTop - gapL * 3) / 4)
            let digitFont = min(56, max(22, cellHL * 0.72))
            for (i, b) in lockButtons.enumerated() {
                if i >= 12 {
                    b.titleLabel?.font = UIFont.boldSystemFont(ofSize: 20)
                    b.frame = CGRect(x: 6, y: 2, width: 44, height: headerH - 4)
                    continue
                }
                let c = CGFloat(i % 3); let r = CGFloat(i / 3)
                b.titleLabel?.font = UIFont.boldSystemFont(ofSize: digitFont)
                b.frame = CGRect(x: gapL + c * (cellWL + gapL),
                                 y: padTop + r * (cellHL + gapL),
                                 width: cellWL, height: cellHL)
            }
            return
        }
        if mode == 3 || mode == 4 {
            // header buttons layout
            let gapH: CGFloat = 3; let hw = w / 10
            for (i, key) in keys.enumerated() where i < buttons.count {
                buttons[i].frame = CGRect(x: gapH + key.col * hw, y: 2,
                                          width: key.colSpan * hw - gapH, height: headerH - 4)
            }
            layoutPanel(w: w, h: h)
            return
        }
        let gap: CGFloat = 3
        let cols = mode == 1 ? 5 : totalCols
        let cellW = max(10, (w - gap * (cols + 1)) / cols)
        let rowsH = h - headerH - suggestH
        let cellH = max(10, (rowsH - gap * 5) / 4)
        for (i, key) in keys.enumerated() {
            guard i < buttons.count else { break }
            if key.row < 0 {
                // header
                let hw = w / 10
                buttons[i].frame = CGRect(x: gap + key.col * hw, y: 2,
                                          width: key.colSpan * hw - gap, height: headerH - 4)
            } else if mode != 1 {
                // Neeche wali row (123/emoji/#$/space/send) thodi bareek
                let bottomH = cellH * 0.85
                let topH = (rowsH - gap * 5 - bottomH) / 3
                let rowH = key.row >= 3 ? bottomH : topH
                let rowY = headerH + suggestH + gap + (key.row >= 3 ? 3 * (topH + gap) : key.row * (topH + gap))
                buttons[i].frame = CGRect(
                    x: gap + key.col * (cellW + gap),
                    y: rowY,
                    width: key.colSpan * cellW + (key.colSpan - 1) * gap,
                    height: rowH)
            } else {
                // Digits baray: side columns patlay, number columns choray
                let weights: [CGFloat] = [0.55, 1.22, 1.22, 1.22, 0.80]
                let unit = (w - gap * 6) / weights.reduce(0, +)
                let c = min(max(Int(key.col), 0), weights.count - 1)
                var x = gap
                for j in 0..<c { x += weights[j] * unit + gap }
                buttons[i].frame = CGRect(
                    x: x,
                    y: headerH + suggestH + gap + key.row * (cellH + gap),
                    width: weights[c] * unit,
                    height: key.rowSpan * cellH + (key.rowSpan - 1) * gap)
            }
        }
    }

    private func layoutPanel(w: CGFloat, h: CGFloat) {
        guard let panel = panelView else { return }
        panel.frame = CGRect(x: 0, y: headerH + suggestH, width: w, height: h - headerH - suggestH)
        let pw = panel.bounds.width; let ph = panel.bounds.height
        guard pw > 0, ph > 0 else { return }
        if mode == 3 {
            // ABC / #$ / delete neeche wali side par
            let bw = pw / 3
            for i in 0..<min(3, panelButtons.count) {
                panelButtons[i].frame = CGRect(x: CGFloat(i) * bw + 3, y: ph - 42, width: bw - 6, height: 38)
            }
            guard let scroll = emojiScroll else { return }
            scroll.frame = CGRect(x: 0, y: 0, width: pw, height: ph - 46)
            let cols = 8
            let cell = pw / CGFloat(cols)
            var y: CGFloat = 0
            var col = 0
            var btnIdx = 3
            for sub in scroll.subviews {
                if sub.tag == 7000 {
                    if col != 0 { y += cell; col = 0 }
                    sub.frame = CGRect(x: 8, y: y, width: pw - 16, height: 18)
                    y += 18
                } else if btnIdx < panelButtons.count {
                    sub.frame = CGRect(x: CGFloat(col) * cell, y: y, width: cell, height: cell)
                    col += 1; btnIdx += 1
                    if col >= cols { col = 0; y += cell }
                }
            }
            if col != 0 { y += cell }
            scroll.contentSize = CGSize(width: pw, height: y + 10)
        } else if mode == 4 {
            panel.viewWithTag(7001)?.frame = CGRect(x: 4, y: 2, width: pw - 8, height: 24)
            let nList = min(2, dictEntries.count)
            if panelButtons.count >= 5 {
                panelButtons[0].frame = CGRect(x: 4, y: 28, width: pw * 0.42, height: 44)
                panelButtons[1].frame = CGRect(x: pw * 0.44, y: 28, width: pw * 0.30, height: 44)
                panelButtons[2].frame = CGRect(x: pw * 0.76, y: 28, width: pw * 0.22, height: 44)
                panelButtons[3].frame = CGRect(x: 4, y: ph - 46, width: 70, height: 42)
                panelButtons[4].frame = CGRect(x: 78, y: ph - 46, width: 52, height: 42)
            }
            var y: CGFloat = 78
            for i in 0..<nList {
                panel.viewWithTag(7100 + i)?.frame = CGRect(x: 10, y: y, width: pw - 60, height: 24)
                let bi = 5 + i
                if bi < panelButtons.count {
                    panelButtons[bi].frame = CGRect(x: pw - 46, y: y, width: 38, height: 24)
                }
                y += 27
            }
            // In-panel QWERTY: field select karke yahin type karo, keyboard gayab nahi hota
            let start = 5 + nList
            let rows = [10, 9, 7]
            let avail = max(90, ph - y - 52)
            let rowH = avail / 3
            var idx = start
            for (r, count) in rows.enumerated() {
                let cellW = pw / 10
                let xOff = (pw - CGFloat(count) * cellW) / 2
                for c in 0..<count {
                    if idx < panelButtons.count {
                        panelButtons[idx].frame = CGRect(x: xOff + CGFloat(c) * cellW + 2,
                            y: y + CGFloat(r) * rowH + 2, width: cellW - 4, height: rowH - 4)
                    }
                    idx += 1
                }
            }
            if idx < panelButtons.count {
                panelButtons[idx].frame = CGRect(x: 134, y: ph - 46, width: pw - 134 - 76, height: 42)
            }
            if idx + 1 < panelButtons.count {
                panelButtons[idx + 1].frame = CGRect(x: pw - 70, y: ph - 46, width: 66, height: 42)
            }
        }
    }

    // MARK: - Actions

    @objc private func keyUp(_ sender: UIButton) {
        hidePreview()
        stopDeleteRepeat()
        if pendingSpace && !cursorMode {
            pendingSpace = false
            let before = textDocumentProxy.documentContextBeforeInput ?? ""
            let trimmed = before.trimmingCharacters(in: .whitespacesAndNewlines)
            let keepCapital = autoCapNext || shiftOnce || capsLock || trimmed.isEmpty
                || trimmed.hasSuffix(".") || trimmed.hasSuffix("!") || trimmed.hasSuffix("?")
                || before.hasSuffix(" ")
            textDocumentProxy.insertText(" ")
            if keepCapital && !manualLower && !capsLock && !shiftOnce { autoCapNext = true }
            alphabetCount = 0; typedBuffer = ""
            rebuild()
        }
    }
    // Cursor popup: space daba kar drag karo to iPhone trackpad ki tarah
    // keys halki ho jati hain aur uper popup ungli ke saath chalta hai.
    // Ungli jahan choro, cursor bilkul wahi rukta hai — wapas nahi jata,
    // space bhi nahi lagta.
    private func showCursorPopup(at loc: CGPoint) {
        let moved = cursorMoved == 0 && cursorMovedY == 0 ? "\u{25c0} \u{25b6}"
            : "\(cursorMoved > 0 ? "+" : "")\(cursorMoved)" + (cursorMovedY != 0 ? "  \(cursorMovedY > 0 ? "\u{25bc}" : "\u{25b2}")\(abs(cursorMovedY))" : "")
        if previewView == nil {
            let bubble = UIView()
            bubble.backgroundColor = isDark ? UIColor(red: 0.32, green: 0.32, blue: 0.34, alpha: 0.97) : UIColor(white: 1, alpha: 0.97)
            bubble.layer.cornerRadius = 13
            bubble.layer.shadowColor = UIColor.black.cgColor
            bubble.layer.shadowOpacity = 0.45
            bubble.layer.shadowRadius = 6
            bubble.layer.shadowOffset = CGSize(width: 0, height: 2)
            bubble.isUserInteractionEnabled = false
            let lab = UILabel()
            lab.textColor = themeText
            lab.font = UIFont.boldSystemFont(ofSize: 24)
            lab.textAlignment = .center
            lab.isUserInteractionEnabled = false
            bubble.addSubview(lab)
            view.addSubview(bubble)
            previewView = bubble; previewLabel = lab
        }
        guard let bubble = previewView, let lab = previewLabel else { return }
        lab.text = moved
        let pw: CGFloat = 110, ph: CGFloat = 56
        let x = min(max(2, loc.x - pw / 2), max(2, view.bounds.width - pw - 2))
        let y = max(0, loc.y - ph - 46)
        bubble.frame = CGRect(x: x, y: y, width: pw, height: ph)
        lab.frame = bubble.bounds
        bubble.isHidden = false
        view.bringSubviewToFront(bubble)
    }

    @objc private func spacePan(_ g: UIPanGestureRecognizer) {
        let loc = g.location(in: view)
        switch g.state {
        case .began:
            pendingSpace = false; cursorMode = true
            cursorStartX = loc.x; cursorStartY = loc.y; cursorMoved = 0; cursorMovedY = 0
            for b in buttons { b.alpha = 0.3 }
            showCursorPopup(at: loc)
        case .changed:
            guard cursorMode else { return }
            // Left/right: 9pt = 1 character, round karke taake choti
            // harkat par bhi cursor theek jagah rukay, jump na kare.
            let steps = Int(((loc.x - cursorStartX) / 9).rounded())
            let diff = steps - cursorMoved
            if diff != 0 {
                textDocumentProxy.adjustTextPosition(byCharacterOffset: diff)
                cursorMoved = steps
            }
            // Uper/neeche: 36pt = 1 line.
            let ySteps = Int(((loc.y - cursorStartY) / 36).rounded())
            var yDiff = ySteps - cursorMovedY
            while yDiff > 0 { moveCursorVertical(down: true); yDiff -= 1 }
            while yDiff < 0 { moveCursorVertical(down: false); yDiff += 1 }
            cursorMovedY = ySteps
            showCursorPopup(at: loc)
        default:
            // Jahan chora, cursor wahi ruk gaya. Popup band, keys wapas.
            cursorMode = false; pendingSpace = false
            for b in buttons { b.alpha = 1 }
            hidePreview()
        }
    }

    private func moveCursorVertical(down: Bool) {
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let after = textDocumentProxy.documentContextAfterInput ?? ""
        let col = (before.components(separatedBy: "\n").last ?? "").count
        if down {
            let rest = after.components(separatedBy: "\n")
            if rest.count > 1 {
                let target = min(col, rest[1].count)
                textDocumentProxy.adjustTextPosition(byCharacterOffset: rest[0].count + 1 + target)
            } else if !after.isEmpty {
                // Wrapped line (newline nahi): takreeban ek line aage.
                textDocumentProxy.adjustTextPosition(byCharacterOffset: min(32, after.count))
            }
        } else {
            let lines = before.components(separatedBy: "\n")
            if lines.count > 1 {
                let prev = lines[lines.count - 2].count
                let target = min(col, prev)
                textDocumentProxy.adjustTextPosition(byCharacterOffset: -(col + 1 + (prev - target)))
            } else if !before.isEmpty {
                textDocumentProxy.adjustTextPosition(byCharacterOffset: -min(32, before.count))
            }
        }
    }

    private func showPreview(for sender: UIButton, title: String) {
        if let bubble = previewView, let lab = previewLabel {
            lab.text = title
            let pw = max(52, sender.frame.width * 1.55)
            var x = sender.frame.midX - pw / 2
            x = min(max(2, x), max(2, view.bounds.width - pw - 2))
            bubble.frame = CGRect(x: x, y: max(0, sender.frame.minY - 68), width: pw, height: 66)
            lab.frame = bubble.bounds
            bubble.isHidden = false
            view.bringSubviewToFront(bubble)
            return
        }
        let pw = max(52, sender.frame.width * 1.55)
        let ph: CGFloat = 66
        var x = sender.frame.midX - pw / 2
        x = min(max(2, x), max(2, view.bounds.width - pw - 2))
        let y = max(0, sender.frame.minY - ph - 2)
        let bubble = UIView(frame: CGRect(x: x, y: y, width: pw, height: ph))
        bubble.backgroundColor = isDark ? UIColor(red: 0.32, green: 0.32, blue: 0.34, alpha: 0.97) : UIColor(white: 1, alpha: 0.97)
        bubble.layer.cornerRadius = 13
        bubble.layer.shadowColor = UIColor.black.cgColor
        bubble.layer.shadowOpacity = 0.45
        bubble.layer.shadowRadius = 6
        bubble.layer.shadowOffset = CGSize(width: 0, height: 2)
        bubble.isUserInteractionEnabled = false
        let lab = UILabel(frame: bubble.bounds)
        lab.text = title
        lab.textColor = themeText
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
        previewView?.isHidden = true
    }

    @objc private func keyDown(_ sender: UIButton) {
        guard sender.tag >= 0, sender.tag < keys.count else { return }
        let key = keys[sender.tag]
        let action = key.action
        // Alphabet mode: letter show nahi, haath lagte hi direct drop.
        // Popup sirf Shortcut/OFF mode mein, jahan type show hota hai.
        if autoMode != 0 && action.count == 1 && action.rangeOfCharacter(from: CharacterSet.letters) != nil {
            showPreview(for: sender, title: key.title)
        } else if autoMode == 0 { hidePreview() }
        switch action {
        case "DEL":
            shortcutTimer?.invalidate(); shortcutTimer = nil
            let wasUpper = uppercase
            textDocumentProxy.deleteBackward()
            startDeleteRepeat()
            if alphabetCount > 0 { alphabetCount -= 1 }
            if !typedBuffer.isEmpty { typedBuffer.removeLast() }
            punctCycle = 0
            checkAutoCap()
            if uppercase != wasUpper { rebuild() }
        case "RET":
            shortcutTimer?.invalidate(); shortcutTimer = nil
            textDocumentProxy.insertText("\n")
            alphabetCount = 0; typedBuffer = ""; autoCapNext = true
        case "SPACE":
            pendingSpace = true; cursorMode = false
            keyFeedback(" ", vibrateOnly: true)
        case "LIMIT_MINUS", "LIMIT_PLUS":
            alphabetLimit = action == "LIMIT_MINUS" ? max(1, alphabetLimit - 1) : min(20, alphabetLimit + 1)
            alphabetCount = 0
            UserDefaults.standard.set(alphabetLimit, forKey: "alphabet_limit")
            // Rebuild nahi: emoji keyboard change nahi hoga, scroll wahi rahega.
            // Sirf Limit wala header button in-place update karo.
            for i in keys.indices where i < buttons.count && keys[i].title.hasPrefix("Limit:") {
                keys[i].title = "Limit: \(alphabetLimit)"
                buttons[i].setTitle(keys[i].title, for: .normal)
            }
        case "SHIFT":
            let now = Date().timeIntervalSince1970
            if capsLock {
                capsLock = false; shiftOnce = false; manualLower = false
            } else if now - lastShiftTap < 0.4 {
                capsLock = true; shiftOnce = false; autoCapNext = false; manualLower = false
            } else if manualLower {
                manualLower = false; shiftOnce = true
            } else if uppercase {
                // pehla capital hai, shift dabane se apni marzi se chota
                manualLower = true; shiftOnce = false
            } else {
                shiftOnce = true
            }
            lastShiftTap = now
            rebuild()
        case "NUM":
            mode = 1; rebuild()
        case "ABC":
            mode = 0; rebuild()
        case "SYM":
            // #$ ek tap = pehla page foran, dusra alag tap = dusra page
            symTapPending = false
            mode = (mode == 2) ? 5 : 2
            rebuild()
        case "SYM2":
            mode = 5; rebuild()
        case "PUNCT":
            // ek click .  do click ,  teen click :
            let now = Date().timeIntervalSince1970
            let chars = [".", ",", ":"]
            if now - lastPunctTap < 0.9 && punctCycle > 0 {
                textDocumentProxy.deleteBackward()
                punctCycle = punctCycle % 3 + 1
            } else {
                punctCycle = 1
            }
            lastPunctTap = now
            textDocumentProxy.insertText(chars[punctCycle - 1])
            typedBuffer = "" 
        case "EMOJI":
            mode = 3; rebuild()
        case "SETTINGS":
            openHostApp()
        case "GLOBE":
            advanceToNextInputMode()
        case "TOGGLE":
            // 1 click Alphabet, 2 click Shortcut, 3 click dono OFF, phir wapas Alphabet.
            autoMode = (autoMode + 1) % 3
            shortcutTimer?.invalidate(); shortcutTimer = nil; typedBuffer = ""
            alphabetCount = 0
            shared.set(autoMode, forKey: "auto_mode"); UserDefaults.standard.set(autoMode, forKey: "auto_mode")
            shared.set(autoSend, forKey: "auto_send_enabled"); UserDefaults.standard.set(autoSend, forKey: "auto_send_enabled")
            // Sirf yehi button update karo, rebuild nahi — emoji keyboard
            // change nahi hoga, scroll wahi rahega jahan tha.
            keys[sender.tag].title = autoTitle
            sender.setTitle(keys[sender.tag].title, for: .normal)
            sender.setTitleColor(autoColor, for: .normal)
        default:
            insert(action)
        }
    }


    private func openHostApp() {
        guard let url = URL(string: "fastkeyboard://settings") else { return }
        // extensionContext keyboard mein success bata kar bhi kuch nahi kholta tha,
        // is liye responder chain pehle aur har haal mein try karo.
        openViaResponderChain(url)
        extensionContext?.open(url, completionHandler: nil)
    }

    private func openViaResponderChain(_ url: URL) {
        var responder: UIResponder? = self
        while let r = responder {
            if NSStringFromClass(type(of: r)) == "UIApplication" {
                let sel3 = NSSelectorFromString("openURL:options:completionHandler:")
                if r.responds(to: sel3) {
                    _ = r.perform(sel3, with: url, with: [String: Any]())
                }
                let sel1 = NSSelectorFromString("openURL:")
                if r.responds(to: sel1) {
                    _ = r.perform(sel1, with: url)
                }
                return
            }
            responder = r.next
        }
    }

    private func insert(_ text: String) {
        if dropping { pendingInserts.append(text); return }
        // Pending shortcut letter rukaa hua hai aur naya letter us shortcut
        // ko aage nahi barhata: pehle wala single drop karo, naya queue mein.
        if autoMode == 1 && shortcutTimer != nil {
            let cand = (typedBuffer + text).lowercased()
            let continues = dictEntries.contains(where: {
                $0[0].lowercased() == cand ||
                ($0[0].lowercased().hasPrefix(cand) && $0[0].count > cand.count)
            })
            if !continues {
                shortcutTimer?.invalidate(); shortcutTimer = nil
                sendNewline()
                pendingInserts.append(text)
                keyFeedback(text)
                return
            }
        }
        // Dictionary shortcut: Pp/PP/pp -> pura word + auto drop
        let isLetter = text.count == 1 && text.rangeOfCharacter(from: CharacterSet.letters) != nil
        if autoMode == 1 && isLetter && !dictEntries.isEmpty {
            let candidate = typedBuffer + text
            if let hit = dictEntries.first(where: { $0[0].lowercased() == candidate.lowercased() }) {
                shortcutTimer?.invalidate(); shortcutTimer = nil
                for _ in 0..<typedBuffer.count { textDocumentProxy.deleteBackward() }
                textDocumentProxy.insertText(hit[1])
                typedBuffer = ""; alphabetCount = 0
                shiftOnce = false
                sendNewline()
                keyFeedback(text)
                return
            }
        }
        // Letter pehle, newline alag — Yalla akela "\n" send karta hai.
        let wasUpper = uppercase
        textDocumentProxy.insertText(text)
        punctCycle = 0
        if isLetter {
            typedBuffer += text
            if typedBuffer.count > 20 { typedBuffer = String(typedBuffer.suffix(20)) }
            // pehla capital, baqi small; caps lock mein capital rehta hai
            if !capsLock && (shiftOnce || autoCapNext || manualLower) {
                shiftOnce = false; autoCapNext = false; manualLower = false
            }
            // agar ye kisi shortcut ki shuruaat hai to drop roko, pura shortcut banne do
            let lower = typedBuffer.lowercased()
            if autoMode == 1 && dictEntries.contains(where: { $0[0].lowercased().hasPrefix(lower) && $0[0].count > lower.count }) {
                if uppercase != wasUpper && mode == 0 { refreshLetterCase() }
                // Shortcut ka pehla letter akela reh jaye to 0.35s baad
                // single auto drop; dusra tap us se pehle aaye to pura word.
                // Auto OFF mein shortcut ON hai: exact shortcut par pura
                // word drop hoga, darmiyan mein koi timed delay nahi.
                keyFeedback(text)
                return
            }
            // Limit 1 par drop foran capital rebuild karega, darmiyan wala
            // rebuild skip — typing mein delay nahi aayega.
            if uppercase != wasUpper && mode == 0 { refreshLetterCase() }
        } else {
            typedBuffer = ""
        }
        guard autoSend else { keyFeedback(text); return }
        // Limit alphabet, digits aur symbols sab par same kaam karta hai.
        // Emoji count nahi hota.
        let countable = CharacterSet.alphanumerics.union(CharacterSet.punctuationCharacters).union(CharacterSet.symbols)
        let isCountable = text.count == 1 && text.rangeOfCharacter(from: countable) != nil
        if alphabetLimit <= 1 {
            if isCountable { sendNewline() }
        } else if isCountable {
            alphabetCount += 1
            if alphabetCount >= alphabetLimit { sendNewline() }
        }
        keyFeedback(text)
    }
}
