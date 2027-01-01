import SwiftUI
import UIKit

func sharedDefaults() -> UserDefaults {
    UserDefaults(suiteName: "group.com.khawar.fastkeyboard") ?? .standard
}

func syncToKeyboard() {
    let d = sharedDefaults()
    let dictData = d.data(forKey: "shortcut_dict") ?? UserDefaults.standard.data(forKey: "shortcut_dict") ?? Data("[]".utf8)
    let entries = (try? JSONDecoder().decode([[String]].self, from: dictData)) ?? []
    let vib = d.object(forKey: "vibrate_level") == nil ? 50 : d.integer(forKey: "vibrate_level")
    let payload: [String: Any] = ["entries": entries, "vibrate": vib]
    if let jd = try? JSONSerialization.data(withJSONObject: payload) {
        UIPasteboard.general.string = "FKDICT1:" + jd.base64EncodedString()
    }
}

@main
struct FastKeyboardApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct DictionaryView: View {
    @State private var entries: [[String]] = []
    @State private var word = ""
    @State private var shortcut = ""
    @State private var msg = ""
    func load() {
        if let d = sharedDefaults().data(forKey: "shortcut_dict"),
           let a = try? JSONDecoder().decode([[String]].self, from: d) { entries = a }
        else if let d = UserDefaults.standard.data(forKey: "shortcut_dict"),
           let a = try? JSONDecoder().decode([[String]].self, from: d) { entries = a; save() }
    }
    func save() {
        if let d = try? JSONEncoder().encode(entries) {
            sharedDefaults().set(d, forKey: "shortcut_dict")
            UserDefaults.standard.set(d, forKey: "shortcut_dict")
            syncToKeyboard()
        }
    }
    var body: some View {
        VStack(spacing: 14) {
            Text("Dictionary").font(.largeTitle).bold()
            Text("Shortcut type karo, pura word auto drop ho jayega").foregroundColor(.secondary)
            TextField("Word (maslan Pakistan)", text: $word)
                .autocapitalization(.words).disableAutocorrection(true)
                .padding().background(Color.secondary.opacity(0.15)).cornerRadius(10)
            TextField("Shortcut (maslan Pp)", text: $shortcut)
                .autocapitalization(.none).disableAutocorrection(true)
                .padding().background(Color.secondary.opacity(0.15)).cornerRadius(10)
            Button("Add +") {
                let w = word.trimmingCharacters(in: .whitespaces)
                let sc = shortcut.trimmingCharacters(in: .whitespaces)
                if w.isEmpty || sc.count < 2 { msg = "Word aur 2+ letter shortcut likho" }
                else {
                    entries.removeAll { $0[0].lowercased() == sc.lowercased() }
                    entries.insert([sc, w], at: 0); save()
                    msg = "Add ho gaya: \(sc) -> \(w). Ab keyboard kholo, sync ho jayega."; word = ""; shortcut = ""
                }
            }.font(.system(size: 19, weight: .bold)).padding(.horizontal, 44).padding(.vertical, 12)
             .background(Color.green).foregroundColor(.white).cornerRadius(10)
            if !msg.isEmpty { Text(msg).foregroundColor(.yellow) }
            List {
                ForEach(Array(entries.enumerated()), id: \.offset) { i, e in
                    HStack {
                        Text(e[0]).bold().foregroundColor(.yellow)
                        Text("->")
                        Text(e[1])
                        Spacer()
                        Button("✕") { entries.remove(at: i); save() }.foregroundColor(.red)
                    }
                }
                .onDelete { idx in entries.remove(atOffsets: idx); save() }
            }
        }.padding().onAppear { load() }
    }
}

struct ContentView: View {
    @State private var autoSend: Bool = {
        let d = sharedDefaults()
        return d.object(forKey: "auto_send_enabled") == nil ? true : d.bool(forKey: "auto_send_enabled")
    }()
    @State private var unlocked: Bool = sharedDefaults().bool(forKey: "ar_unlocked_v2") || UserDefaults.standard.bool(forKey: "ar_unlocked_v2")
    @State private var codeInput: String = ""
    @State private var wrong: Bool = false
    @State private var showDict = false
    @State private var vibrate: Double = {
        let d = sharedDefaults()
        return d.object(forKey: "vibrate_level") == nil ? 50 : Double(d.integer(forKey: "vibrate_level"))
    }()

    var body: some View {
        if showDict {
            VStack {
                HStack { Button("< Back") { showDict = false }; Spacer() }.padding(.horizontal)
                DictionaryView()
            }
        } else {
        VStack(spacing: 20) {
            Text("Fast Keyboard").font(.largeTitle).bold()
            Text("Version 3.0").foregroundColor(.secondary)
            if !unlocked {
                Text("Keyboard lock hai. Code daalo phir unlock hoga.").multilineTextAlignment(.center)
                SecureField("Code", text: $codeInput)
                    .keyboardType(.asciiCapable).autocapitalization(.none).disableAutocorrection(true)
                    .multilineTextAlignment(.center).font(.title).padding()
                    .background(Color.secondary.opacity(0.15)).cornerRadius(10)
                if wrong { Text("Ghalat code, dobara try karo.").foregroundColor(.red) }
                Button("Unlock") {
                    if codeInput == "@7630614" {
                        sharedDefaults().set(true, forKey: "ar_unlocked_v2")
                        UserDefaults.standard.set(true, forKey: "ar_unlocked_v2")
                        unlocked = true; wrong = false
                    } else { wrong = true; codeInput = "" }
                }.font(.system(size: 20, weight: .bold)).padding(.horizontal, 40).padding(.vertical, 12)
                 .background(Color.blue).foregroundColor(.white).cornerRadius(10)
                Text("Note: keyboard pehli dafa khulne par wahan bhi ek dafa code daalna hoga.")
                    .font(.footnote).foregroundColor(.secondary).multilineTextAlignment(.center)
            } else {
                Toggle("Auto-Send", isOn: $autoSend).padding()
                    .onChange(of: autoSend) { v in
                        sharedDefaults().set(v, forKey: "auto_send_enabled")
                        UserDefaults.standard.set(v, forKey: "auto_send_enabled")
                    }
                Text(autoSend ? "ON: har letter/digit dabate hi send try hoga."
                              : "OFF: normal typing hogi, send return button se hoga.")
                    .multilineTextAlignment(.center).foregroundColor(.secondary)
                Button("📖 Dictionary") { showDict = true }
                    .font(.system(size: 21, weight: .bold)).padding(.horizontal, 44).padding(.vertical, 14)
                    .background(Color.blue).foregroundColor(.white).cornerRadius(12)
                VStack {
                    Text("Vibrate: \(Int(vibrate))").bold()
                    Slider(value: $vibrate, in: 0...100, step: 1) { editing in
                        if !editing {
                            sharedDefaults().set(Int(vibrate), forKey: "vibrate_level")
                            UserDefaults.standard.set(Int(vibrate), forKey: "vibrate_level")
                            syncToKeyboard()
                            if vibrate > 0 { UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: CGFloat(vibrate / 100)) }
                        }
                    }
                    Text("0 = band, 100 = tez. Keyboard kholne par sync hoga.").font(.footnote).foregroundColor(.secondary)
                }.padding(.horizontal)
                Text("Keyboard ON karne ke liye:\nSettings > General > Keyboard > Keyboards > Add New Keyboard > Fast Keyboard\nPhir Fast Keyboard par tap karke Allow Full Access ON karo.")
                    .multilineTextAlignment(.center).font(.footnote)
            }
            Spacer()
        }.padding()
        }
    }
}
