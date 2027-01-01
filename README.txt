Fast Keyboard - iOS IPA (GBox ke liye)
=====================================

MASLA KYA THA:
Pehli IPA Linux par bani thi, us mein asal compiled iOS binary hi nahi thi
(sirf Swift source aur Info.plist thay). Is liye GBox ne "Signing Error"
diya - sign karne ke liye binary hona lazmi hai.

SAHI TAREEQA:
Asal IPA Mac/Xcode se banti hai. Yahan Mac nahi, is liye GitHub Actions ka
macOS runner use hoga. Is folder mein sab tayyar hai:
- project.yml (XcodeGen - app + keyboard extension targets)
- FastKeyboard/FastKeyboardApp.swift (app, Auto-Send toggle)
- FastKeyboardExtension/KeyboardViewController.swift (keyboard)
- .github/workflows/build-ipa.yml (macos-latest par unsigned IPA build)

Bundle IDs: com.khawar.fastkeyboard / com.khawar.fastkeyboard.keyboard
App Group: group.com.khawar.fastkeyboard (agar GBox signing mein ye strip
ho jaye to code standard UserDefaults par fallback kar leta hai).

BLOCKER (2026-12-31):
GitHub connected hai (khawardiwana9-a11y), lekin Muse GitHub App ko naya
repository banane ki permission nahi mili:
"403 Resource not accessible by integration"
Aur App kisi existing repo par installed bhi nahi hai.

KHawar ko sirf ye karna hai, phir Muse baaki sab kar dega:
1) github.com par naya repo banao: fast-keyboard-ios (public ya private)
2) Muse GitHub App install karke us repo ko select karo:
   https://github.com/apps/meta-muse-ai/installations/new
3) Chat mein bata do "repo ban gaya" - Muse code push karega, Actions
   workflow chalega, real arm64 IPA download karke bhej dega.

Ya khud karna ho to: is folder ki files repo mein upload kar do, Actions
tab mein "Build IPA" workflow khud chalega, artifact "FastKeyboard-ipa"
download kar lo.

GBOX SE INSTALL (real IPA milne ke baad):
1) GBox mein IPA import karo > Sign > Install
2) Settings > General > Keyboard > Keyboards > Add New Keyboard >
   Fast Keyboard
3) Fast Keyboard par tap karke Allow Full Access ON karo

AUTO-SEND KI HAQEEQAT:
iOS keyboard Yalla Ludo ka Send button nahi daba sakta, Apple ne rok rakha
hai. Auto-Send ON ho to har letter/digit ke baad newline jata hai - jin
apps mein return = send hai wahan chalega, Yalla mein Send khud dabana
parega. Android APK mein ye Accessibility se ho jata hai.
v2.9
v3.1

v3.3

v3.3 unlock fix rebuild

v3.4

v3.5
