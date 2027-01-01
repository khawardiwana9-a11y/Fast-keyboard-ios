import SwiftUI

func sharedDefaults() -> UserDefaults { .standard }

@main
struct FastKeyboardApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @State private var autoSend: Bool = {
        let d = sharedDefaults()
        return d.object(forKey: "auto_send_enabled") == nil ? true : d.bool(forKey: "auto_send_enabled")
    }()
    @State private var unlocked: Bool = sharedDefaults().bool(forKey: "ar_unlocked_v2")
    @State private var codeInput: String = ""
    @State private var wrong: Bool = false

    var body: some View {
        VStack(spacing: 20) {
            Text("Fast Keyboard").font(.largeTitle).bold()
            Text("Version 2.0").foregroundColor(.secondary)
            if !unlocked {
                Text("Keyboard lock hai. Code daalo phir unlock hoga.")
                    .multilineTextAlignment(.center)
                SecureField("Code", text: $codeInput)
                    .keyboardType(.asciiCapable)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .multilineTextAlignment(.center)
                    .font(.title)
                    .padding()
                    .background(Color.secondary.opacity(0.15))
                    .cornerRadius(10)
                if wrong {
                    Text("Ghalat code, dobara try karo.").foregroundColor(.red)
                }
                Button("Unlock") {
                    if codeInput == "@302613352" {
                        sharedDefaults().set(true, forKey: "ar_unlocked_v2")
                        unlocked = true
                        wrong = false
                    } else {
                        wrong = true
                        codeInput = ""
                    }
                }
                .font(.system(size: 20, weight: .bold))
                .padding(.horizontal, 40).padding(.vertical, 12)
                .background(Color.blue).foregroundColor(.white).cornerRadius(10)
                Text("Note: keyboard pehli dafa khulne par wahan bhi ek dafa code daalna hoga.")
                    .font(.footnote).foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            } else {
                Toggle("Auto-Send", isOn: $autoSend)
                    .padding()
                    .onChange(of: autoSend) { value in
                        sharedDefaults().set(value, forKey: "auto_send_enabled")
                    }
                Text(autoSend
                     ? "ON: har letter/digit dabate hi send try hoga."
                     : "OFF: normal typing hogi, send return button se hoga.")
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                Text("Keyboard ON karne ke liye:\nSettings > General > Keyboard > Keyboards > Add New Keyboard > Fast Keyboard\nPhir Fast Keyboard par tap karke Allow Full Access ON karo.")
                    .multilineTextAlignment(.center)
                    .font(.footnote)
            }
            Spacer()
        }
        .padding()
    }
}
