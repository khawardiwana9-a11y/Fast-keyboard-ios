import SwiftUI

let appGroupID = "group.com.khawar.fastkeyboard"
func sharedDefaults() -> UserDefaults {
    UserDefaults(suiteName: appGroupID) ?? .standard
}

@main
struct FastKeyboardApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @State private var autoSend: Bool = {
        let d = sharedDefaults()
        return d.object(forKey: "auto_send_enabled") == nil ? true : d.bool(forKey: "auto_send_enabled")
    }()

    var body: some View {
        VStack(spacing: 20) {
            Text("Fast Keyboard").font(.largeTitle).bold()
            Text("Version 1.4").foregroundColor(.secondary)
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
            Spacer()
        }
        .padding()
    }
}
