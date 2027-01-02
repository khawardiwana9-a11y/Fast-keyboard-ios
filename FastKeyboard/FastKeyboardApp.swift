import SwiftUI
import UIKit
import Photos
import AVFoundation

func sharedDefaults() -> UserDefaults {
    UserDefaults(suiteName: "group.com.khawar.fastkeyboard") ?? .standard
}

func syncToKeyboard() {
    let d = sharedDefaults()
    let dictData = d.data(forKey: "shortcut_dict") ?? UserDefaults.standard.data(forKey: "shortcut_dict") ?? Data("[]".utf8)
    let entries = (try? JSONDecoder().decode([[String]].self, from: dictData)) ?? []
    let vib = d.object(forKey: "vibrate_level") == nil ? 50 : d.integer(forKey: "vibrate_level")
    let snd = d.object(forKey: "sound_level") == nil ? 50 : d.integer(forKey: "sound_level")
    var payload: [String: Any] = ["entries": entries, "vibrate": vib, "sound": snd]
    if let bg = d.data(forKey: "bg_image_data") ?? UserDefaults.standard.data(forKey: "bg_image_data") {
        payload["bg"] = bg.base64EncodedString()
    } else {
        payload["bg"] = ""
    }
    if let jd = try? JSONSerialization.data(withJSONObject: payload) {
        UIPasteboard.general.string = "FKDICT1:" + jd.base64EncodedString()
    }
}


struct ImagePicker: UIViewControllerRepresentable {
    var onPick: (UIImage) -> Void
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .photoLibrary
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coord { Coord(onPick: onPick) }
    class Coord: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        var onPick: (UIImage) -> Void
        init(onPick: @escaping (UIImage) -> Void) { self.onPick = onPick }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { onPick(img) }
            picker.dismiss(animated: true)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { picker.dismiss(animated: true) }
    }
}

func compressedJPEG(_ img: UIImage) -> Data? {
    let maxSide: CGFloat = 520
    let scale = min(1, maxSide / max(img.size.width, img.size.height))
    let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
    let r = UIGraphicsImageRenderer(size: size)
    let small = r.image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
    return small.jpegData(compressionQuality: 0.45)
}

// Picture ko apni marzi se uper/neeche/left/right kar ke select karo.
// Drag se position, pinch ya +/- se zoom, arrow buttons se bhi adjust hota hai.
struct CropView: View {
    var image: UIImage
    var onSave: (Data) -> Void
    var onCancel: () -> Void
    @State private var offsetX: CGFloat = 0
    @State private var offsetY: CGFloat = 0
    @State private var scale: CGFloat = 1
    @State private var dragStartX: CGFloat = 0
    @State private var dragStartY: CGFloat = 0
    @State private var pinchStart: CGFloat = 1

    private let pw: CGFloat = 320
    private let ph: CGFloat = 440
    private var baseScale: CGFloat { max(pw / max(image.size.width, 1), ph / max(image.size.height, 1)) }
    private var dispW: CGFloat { image.size.width * baseScale * scale }
    private var dispH: CGFloat { image.size.height * baseScale * scale }
    private func clampOffset() {
        let mx = max(0, (dispW - pw) / 2)
        let my = max(0, (dispH - ph) / 2)
        offsetX = min(mx, max(-mx, offsetX))
        offsetY = min(my, max(-my, offsetY))
    }
    private func render() -> Data? {
        let rw: CGFloat = 520
        let rh: CGFloat = 715
        let ratio = rw / pw
        let r = UIGraphicsImageRenderer(size: CGSize(width: rw, height: rh))
        let img = r.image { _ in
            UIColor.black.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: rw, height: rh))
            let w = dispW * ratio
            let h = dispH * ratio
            let x = (rw - w) / 2 + offsetX * ratio
            let y = (rh - h) / 2 + offsetY * ratio
            image.draw(in: CGRect(x: x, y: y, width: w, height: h))
        }
        return img.jpegData(compressionQuality: 0.6)
    }
    var body: some View {
        VStack(spacing: 14) {
            Text("Picture adjust karo").font(.title2).bold()
            Text("Drag karke uper neeche left right karo, pinch se bara/chota")
                .font(.footnote).foregroundColor(Color.primary.opacity(0.78)).multilineTextAlignment(.center)
            ZStack {
                Color.black
                Image(uiImage: image)
                    .resizable()
                    .frame(width: dispW, height: dispH)
                    .offset(x: offsetX, y: offsetY)
            }
            .frame(width: pw, height: ph)
            .clipped()
            .cornerRadius(12)
            .gesture(DragGesture()
                .onChanged { v in
                    offsetX = dragStartX + v.translation.width
                    offsetY = dragStartY + v.translation.height
                    clampOffset()
                }
                .onEnded { _ in dragStartX = offsetX; dragStartY = offsetY })
            .simultaneousGesture(MagnificationGesture()
                .onChanged { v in
                    scale = min(3, max(1, pinchStart * v))
                    clampOffset()
                }
                .onEnded { _ in pinchStart = scale; dragStartX = offsetX; dragStartY = offsetY })
            HStack(spacing: 18) {
                Button("⬅️") { offsetX -= 20; clampOffset(); dragStartX = offsetX }
                Button("⬆️") { offsetY -= 20; clampOffset(); dragStartY = offsetY }
                Button("⬇️") { offsetY += 20; clampOffset(); dragStartY = offsetY }
                Button("➡️") { offsetX += 20; clampOffset(); dragStartX = offsetX }
                Button("➖") { scale = max(1, scale - 0.15); pinchStart = scale; clampOffset(); dragStartX = offsetX; dragStartY = offsetY }
                Button("➕") { scale = min(3, scale + 0.15); pinchStart = scale; clampOffset(); dragStartX = offsetX; dragStartY = offsetY }
            }.font(.system(size: 24))
            HStack(spacing: 16) {
                Button("Cancel") { onCancel() }
                    .font(.system(size: 18, weight: .bold)).padding(.horizontal, 30).padding(.vertical, 12)
                    .background(Color.gray).foregroundColor(.white).cornerRadius(12)
                Button("Save karo") { if let d = render() { onSave(d) } }
                    .font(.system(size: 18, weight: .bold)).padding(.horizontal, 30).padding(.vertical, 12)
                    .background(Color.green).foregroundColor(.white).cornerRadius(12)
            }
        }.padding()
    }
}

// App open hotay hi Khawar ki music, 19 seconds, volume 10%.
final class OpenMusicPlayer {
    static let shared = OpenMusicPlayer()
    private var player: AVAudioPlayer?
    func play() {
        if player?.isPlaying == true { return }
        guard let data = Data(base64Encoded: OpenMusic.base64, options: .ignoreUnknownCharacters) else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        player = try? AVAudioPlayer(data: data)
        player?.volume = 0.1
        player?.prepareToPlay()
        player?.play()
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
    @FocusState private var fieldFocused: Bool
    func dismissKeyboard() {
        fieldFocused = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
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
            Text("Shortcut type karo, pura word auto drop ho jayega").foregroundColor(Color.primary.opacity(0.78))
            TextField("Word (maslan Pakistan)", text: $word)
                .focused($fieldFocused)
                .autocapitalization(.words).disableAutocorrection(true)
                .padding().background(Color.secondary.opacity(0.15)).cornerRadius(10)
            TextField("Shortcut (maslan Pp)", text: $shortcut)
                .focused($fieldFocused)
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
                    dismissKeyboard()
                }
            }.font(.system(size: 19, weight: .bold)).padding(.horizontal, 44).padding(.vertical, 12)
             .background(Color.green).foregroundColor(.white).cornerRadius(10)
            if !msg.isEmpty { Text(msg).foregroundColor(.orange).bold() }
            List {
                ForEach(Array(entries.enumerated()), id: \.offset) { i, e in
                    HStack {
                        Text(e[0]).bold().foregroundColor(.orange)
                        Text("->")
                        Text(e[1])
                        Spacer()
                        Button("✕") { entries.remove(at: i); save() }.foregroundColor(.red)
                    }
                }
                .onDelete { idx in entries.remove(atOffsets: idx); save() }
            }
        }.padding().background(Color(uiColor: UIColor.systemBackground)).foregroundColor(.primary).onAppear { load() }
        // Likhne ki jagah ke ilawa kahin bhi click karo, keyboard band ho jayega.
        .background(Color.clear.contentShape(Rectangle()).onTapGesture { dismissKeyboard() })
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { dismissKeyboard() }
            }
        }
    }
}

struct ContentView: View {
    @State private var autoMode: Int = {
        let d = sharedDefaults()
        if d.object(forKey: "auto_mode") != nil { return min(2, max(0, d.integer(forKey: "auto_mode"))) }
        return (d.object(forKey: "auto_send_enabled") == nil ? true : d.bool(forKey: "auto_send_enabled")) ? 0 : 1
    }()
    @State private var unlocked: Bool = sharedDefaults().bool(forKey: "ar_unlocked_v2") || UserDefaults.standard.bool(forKey: "ar_unlocked_v2")
    @State private var codeInput: String = ""
    @State private var wrong: Bool = false
    @State private var showDict = false
    @State private var showPicker = false
    @State private var pendingImage: UIImage? = nil
    @State private var showCrop = false
    @State private var bgImage: UIImage? = {
        if let d = sharedDefaults().data(forKey: "bg_image_data") ?? UserDefaults.standard.data(forKey: "bg_image_data") {
            return UIImage(data: d)
        }
        return nil
    }()
    @State private var vibrate: Double = {
        let d = sharedDefaults()
        return d.object(forKey: "vibrate_level") == nil ? 50 : Double(d.integer(forKey: "vibrate_level"))
    }()
    @State private var sound: Double = {
        let d = sharedDefaults()
        return d.object(forKey: "sound_level") == nil ? 50 : Double(d.integer(forKey: "sound_level"))
    }()

    var body: some View {
        if showDict {
            VStack {
                HStack { Button("< Back") { showDict = false }; Spacer() }.padding(.horizontal)
                DictionaryView()
            }.background(Color(uiColor: UIColor.systemBackground)).foregroundColor(.primary)
        } else {
        GeometryReader { geo in
        ZStack {
            Color(uiColor: UIColor.systemBackground).ignoresSafeArea()
            if let data = Data(base64Encoded: BgImage.base64, options: .ignoreUnknownCharacters),
               let bg = UIImage(data: data) {
                // Pic bilkul middle mein, screen se bahir nahi jayegi
                Image(uiImage: bg).resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                Color(uiColor: UIColor { trait in trait.userInterfaceStyle == .dark ? UIColor.black.withAlphaComponent(0.55) : UIColor.white.withAlphaComponent(0.68) })
                    .frame(width: geo.size.width, height: geo.size.height)
            }
        ScrollView {
        VStack(alignment: .center, spacing: 20) {
            Text("\u{13029}𝐀𝐑\u{1302a}").font(.system(size: 22, weight: .bold)).foregroundColor(.primary)
                .frame(maxWidth: .infinity, alignment: .center)
            Text("Fast Keyboard").font(.largeTitle).bold().foregroundColor(.primary)
            Text("Version 1.0").foregroundColor(Color.primary.opacity(0.72))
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
                    .font(.footnote).foregroundColor(Color.primary.opacity(0.78)).multilineTextAlignment(.center)
            } else {
                Picker("Auto", selection: $autoMode) {
                    Text("Alphabet").tag(0)
                    Text("Shortcut").tag(1)
                    Text("OFF").tag(2)
                }.pickerStyle(.segmented).frame(maxWidth: .infinity, alignment: .center)
                    .onChange(of: autoMode) { v in
                        sharedDefaults().set(v, forKey: "auto_mode")
                        UserDefaults.standard.set(v, forKey: "auto_mode")
                        sharedDefaults().set(v == 0, forKey: "auto_send_enabled")
                        UserDefaults.standard.set(v == 0, forKey: "auto_send_enabled")
                    }
                Text(autoMode == 0 ? "Alphabet: har letter direct drop hoga, shortcut OFF rahega."
                     : (autoMode == 1 ? "Shortcut: Pp likhne par pura word drop hoga, alphabet auto OFF rahega."
                                      : "OFF: dono auto band, khud likh kar drop karne par hi jayega."))
                    .multilineTextAlignment(.center).foregroundColor(Color.primary.opacity(0.78))
                    .frame(maxWidth: .infinity, alignment: .center)
                Button("📖 Dictionary") { showDict = true }
                    .font(.system(size: 21, weight: .bold)).padding(.horizontal, 44).padding(.vertical, 14)
                    .background(Color.blue).foregroundColor(.white).cornerRadius(12)
                Button("🖼 Gallery se picture lagao") {
                    PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
                        DispatchQueue.main.async {
                            if status == .authorized || status == .limited { showPicker = true }
                        }
                    }
                }
                    .font(.system(size: 18, weight: .bold)).padding(.horizontal, 30).padding(.vertical, 12)
                    .background(Color.purple).foregroundColor(.white).cornerRadius(12)
                if bgImage != nil {
                    Button("Picture hatao (purani wali)") {
                        sharedDefaults().removeObject(forKey: "bg_image_data")
                        UserDefaults.standard.removeObject(forKey: "bg_image_data")
                        bgImage = nil
                        syncToKeyboard()
                    }.foregroundColor(.red)
                }
                if let current = bgImage {
                    Button("↕️ Picture position adjust karo") {
                        pendingImage = current
                        showCrop = true
                    }
                    .font(.system(size: 16, weight: .bold)).padding(.horizontal, 24).padding(.vertical, 10)
                    .background(Color.orange).foregroundColor(.white).cornerRadius(12)
                }
                Text("Picture lagane ke baad keyboard ek dafa kholo, background lag jayega.")
                    .font(.footnote).foregroundColor(Color.primary.opacity(0.78)).multilineTextAlignment(.center).frame(maxWidth: .infinity, alignment: .center)
                VStack {
                    Text("Vibrate: \(Int(vibrate))").bold().foregroundColor(.primary)
                    Slider(value: $vibrate, in: 0...100, step: 1) { editing in
                        if !editing {
                            sharedDefaults().set(Int(vibrate), forKey: "vibrate_level")
                            UserDefaults.standard.set(Int(vibrate), forKey: "vibrate_level")
                            syncToKeyboard()
                            if vibrate > 0 { UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: CGFloat(vibrate / 100)) }
                        }
                    }
                    .accentColor(.green)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .background(Color(uiColor: UIColor { trait in trait.userInterfaceStyle == .dark ? UIColor.black.withAlphaComponent(0.45) : UIColor.white.withAlphaComponent(0.72) }))
                    .cornerRadius(12)
                    Text("0 = band, 100 = tez. Keyboard kholne par sync hoga.").font(.footnote).foregroundColor(Color.primary.opacity(0.78)).multilineTextAlignment(.center).frame(maxWidth: .infinity, alignment: .center)
                    .onChange(of: vibrate) { v in
                        sharedDefaults().set(Int(v), forKey: "vibrate_level")
                        UserDefaults.standard.set(Int(v), forKey: "vibrate_level")
                        syncToKeyboard()
                    }
                }.frame(maxWidth: .infinity, alignment: .center)
                VStack {
                    Text("Keyboard Sound: \(Int(sound))").bold().foregroundColor(.primary)
                    Slider(value: $sound, in: 0...100, step: 1)
                    .accentColor(.green)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .background(Color(uiColor: UIColor { trait in trait.userInterfaceStyle == .dark ? UIColor.black.withAlphaComponent(0.45) : UIColor.white.withAlphaComponent(0.72) }))
                    .cornerRadius(12)
                    Text("0 = band, 100 = tez awaz. Keyboard kholne par sync hoga.").font(.footnote).foregroundColor(Color.primary.opacity(0.78)).multilineTextAlignment(.center).frame(maxWidth: .infinity, alignment: .center)
                    .onChange(of: sound) { v in
                        sharedDefaults().set(Int(v), forKey: "sound_level")
                        UserDefaults.standard.set(Int(v), forKey: "sound_level")
                        syncToKeyboard()
                    }
                }.frame(maxWidth: .infinity, alignment: .center)
                Text("Keyboard ON karne ke liye:\nSettings > General > Keyboard > Keyboards > Add New Keyboard > Fast Keyboard\nPhir Fast Keyboard par tap karke Allow Full Access ON karo.")
                    .multilineTextAlignment(.center).font(.footnote).frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
        .frame(width: geo.size.width, alignment: .center)
        }
        .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(width: geo.size.width, height: geo.size.height)
        }
        .sheet(isPresented: $showPicker) {
            ImagePicker { img in
                pendingImage = img
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showCrop = true }
            }
        }
        .sheet(isPresented: $showCrop) {
            if let img = pendingImage {
                CropView(image: img, onSave: { data in
                    sharedDefaults().set(data, forKey: "bg_image_data")
                    UserDefaults.standard.set(data, forKey: "bg_image_data")
                    bgImage = UIImage(data: data)
                    syncToKeyboard()
                    showCrop = false
                    pendingImage = nil
                }, onCancel: {
                    showCrop = false
                    pendingImage = nil
                })
            }
        }
        .onOpenURL { _ in
            // Gear button se app khula hai, setting page samne hai.
            showDict = false
        }
        .onAppear {
            // Taaza vibrate/sound/picture/dictionary keyboard ko bhej do,
            // taake purani clipboard value se keyboard purana na rahe.
            syncToKeyboard()
            OpenMusicPlayer.shared.play()
        }
        }
    }
}
