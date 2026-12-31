import SwiftUI

// Fast Keyboard - container app
// Auto-Send setting App Group UserDefaults mein save hoti hai
// taake keyboard extension bhi wohi setting parh sake.
let appGroupID = "group.com.khawar.fastkeyboard"

@main
struct FastKeyboardApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @AppStorage("auto_send_enabled", store: UserDefaults(suiteName: appGroupID))
    private var autoSend: Bool = true

    var body: some View {
        VStack(spacing: 20) {
            Text("Fast Keyboard").font(.largeTitle).bold()
            Toggle("Auto-Send", isOn: $autoSend)
                .padding()
            Text(autoSend
                 ? "ON: har letter/digit dabate hi newline ke saath send try hoga."
                 : "OFF: normal typing hogi, send \u{23ce} button se hoga.")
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
