<p align="center"><img src="Assets/Nogrammerly-logo.png" width="520" alt="Nogrammerly"></p>

<p align="center"><b>The free, open-source, 100% on-device Grammarly alternative for Mac, Windows and iPhone.</b><br>
Spelling, grammar, clarity and tone checks plus one-click rewrites, in Slack, Teams, Outlook, Mail, Zoom, Notepad and almost every other app.<br>
Powered by the AI built into your device: Apple Intelligence on Mac and iPhone, Phi Silica on Windows Copilot+ PCs. Your writing never leaves your device.</p>

<p align="center">
  <a href="https://github.com/gaurabh-pei/nogrammerly/releases/latest"><img src="https://img.shields.io/github/v/release/gaurabh-pei/nogrammerly?label=release&color=4f46e5" alt="Latest release"></a>
  <a href="https://github.com/gaurabh-pei/nogrammerly/stargazers"><img src="https://img.shields.io/github/stars/gaurabh-pei/nogrammerly?style=flat&color=f59e0b&logo=github" alt="GitHub stars"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011%20(beta)-0078D4?logo=windows" alt="Windows 10 and 11 (beta)">
  <img src="https://img.shields.io/badge/iOS-26%2B%20(beta)-black?logo=apple" alt="iOS 26+ (beta)">
  <img src="https://img.shields.io/badge/privacy-100%25%20on--device-16a34a?logo=letsencrypt&logoColor=white" alt="100% on-device">
  <a href="https://github.com/gaurabh-pei/nogrammerly/actions/workflows/swift.yml"><img src="https://github.com/gaurabh-pei/nogrammerly/actions/workflows/swift.yml/badge.svg" alt="Mac build"></a>
  <a href="https://github.com/gaurabh-pei/nogrammerly/actions/workflows/windows.yml"><img src="https://github.com/gaurabh-pei/nogrammerly/actions/workflows/windows.yml/badge.svg" alt="Windows build"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
</p>

<p align="center">
  <a href="https://github.com/gaurabh-pei/nogrammerly/releases/latest/download/Nogrammerly-Installer.dmg"><img src="Assets/readme/download-mac.svg" width="270" alt="Download for Mac (.dmg)"></a>
  <a href="https://github.com/gaurabh-pei/nogrammerly/releases/latest/download/Nogrammerly-Windows-x64.zip"><img src="Assets/readme/download-windows-x64.svg" width="270" alt="Download for Windows x64 (.zip, beta)"></a>
  <a href="https://github.com/gaurabh-pei/nogrammerly/releases/latest/download/Nogrammerly-Windows-arm64.zip"><img src="Assets/readme/download-windows-arm64.svg" width="270" alt="Download for Windows on Arm (.zip, beta)"></a>
  <a href="https://github.com/gaurabh-pei/nogrammerly/releases/latest/download/Nogrammerly-iOS-unsigned.ipa"><img src="Assets/readme/download-iphone.svg" width="270" alt="Download for iPhone and iPad (.ipa to sideload, beta)"></a>
</p>

<p align="center"><sub>Each button starts the download straight away. Mac: 18 MB · Windows: about 110 MB · iPhone: 3 MB (<a href="#iphone-install">how to install</a>) · <a href="https://github.com/gaurabh-pei/nogrammerly/releases">All releases</a> · <a href="#install">Install steps</a> · <a href="#how-it-works">How it works</a> · <a href="CONTRIBUTING.md">Contribute</a></sub></p>

<p align="center"><img src="Assets/demo.gif" width="820" alt="Nogrammerly fixing spelling and wordiness with a right-click, then rewriting the message in a professional tone"></p>

### At a glance

| | 🍎 Mac | 🪟 Windows (beta) | 📱 iPhone/iPad (beta) |
|---|---|---|---|
| Works straight away | Spelling, grammar and style checks | Spelling and style checks | Spelling and style checks |
| Also needs | macOS 26+ with Apple Intelligence for AI proofreading and rewrites | A Copilot+ PC with Developer Mode on for AI (Phi Silica) | Apple Intelligence for grammar and rewrites |
| One-time setup | Allow it in **Privacy & Security** (not notarized yet), then grant **Accessibility** | **More info › Run anyway** (not code-signed yet) | Sideload with your Apple ID, then turn on the keyboard |
| Runs on | macOS 14+, Apple silicon | Windows 10 2004+ or 11, x64 or Arm | iOS 26+ |

Does it work in the app you use? See the [app compatibility list](docs/COMPATIBILITY.md), and [tell us](https://github.com/gaurabh-pei/nogrammerly/issues/new?template=app_compatibility.yml) if your app isn't there.

---

## 🔒 Why Nogrammerly?

Cloud writing assistants read everything you type, including private Slack DMs, work email and medical notes, and send it to their servers. Nogrammerly does the same job **entirely on your computer**, using the language model built into it: Apple Intelligence on a Mac, Phi Silica on a Windows Copilot+ PC.

<p align="center"><img src="Assets/readme/comparison.svg" width="860" alt="Comparison. Nogrammerly: text stays on your device, free, no account, works offline, open source (MIT), Mac and Windows. Cloud writing assistants: text sent to their servers, free tier then a subscription, account required, no offline mode, closed source, platforms vary."></p>

<p align="center"><img src="Assets/readme/privacy.svg" width="860" alt="Cloud assistants send what you type over the internet to their servers. Nogrammerly runs spell checking, rules and on-device AI on your Mac or PC, and nothing is sent over the network."></p>

Don't take our word for it: [check it yourself](docs/PRIVACY.md) with `lsof`, a firewall app or Resource Monitor.

<details>
<summary>Comparison as a text table</summary>

| | Nogrammerly | Cloud writing assistants |
|---|---|---|
| Where your text goes | ✅ **Stays on your device** | ❌ Sent to their servers |
| Price | ✅ **Free** | ❌ Free tier, then a subscription |
| Account needed | ✅ **No** | ❌ Yes |
| Works offline | ✅ **Yes** | ❌ No |
| Source code | ✅ **Open (MIT)** | ❌ Closed |
| Platforms | ✅ **Mac, Windows and iPhone/iPad** | ➖ Varies |

</details>

## ✨ Features

<p align="center"><img src="Assets/readme/underlines.svg" width="860" alt="A message with coloured underlines: purple under 'I think' (delivery), red under 'recieve' (correctness), blue under 'in order to' (clarity) and orange under 'very' (style). The field button shows 4 issues."></p>

<table>
<tr>
<td width="33%" valign="top">

### 🌍 Works everywhere
Underlines problems in the text field you're typing in, in almost any app: Slack, Teams, Mail, Outlook, Notes, Zoom and more.

</td>
<td width="33%" valign="top">

### 🖱️ Right-click to fix
Right-click an underline to **Replace**, **Copy suggestion**, **Rewrite sentence**, **Ignore** or **Add to dictionary**.

</td>
<td width="33%" valign="top">

### ✦ One-click rewrites
The floating button in the corner of the field rewrites the **selection** or the **whole text** as Professional, Friendly, Confident or Concise.

</td>
</tr>
<tr>
<td valign="top">

### 🟢 Live issue count
The field button is a green ✦ when there's nothing to fix and turns red with a count when there is. The ✦ icon in the Mac menu bar or Windows notification area shows the same.

</td>
<td valign="top">

### 📝 Built-in editor
On the Mac and iPhone, a writing window with a writing score, a tone picker and a ✦ Rewrite button.

</td>
<td valign="top">

### 🔒 Private by design
The system spell checker, built-in style rules and the on-device model do all the work. Without AI hardware you still get spelling, grammar and style checks.

</td>
</tr>
</table>

### 📱 iPhone and iPad keyboard (beta)

iOS doesn't let apps draw over other apps, so on iPhone and iPad Nogrammerly is a **keyboard**. Type in Messages, Mail, Slack, WhatsApp or any other app, and fixes appear above the keys. Tap a chip to fix it, or press and hold to ignore it. ✦ rewrites what you've typed in a professional, friendly, confident or concise tone, with a preview first. The keyboard **doesn't ask for Full Access**, so iOS blocks it from the network.

<p align="center">
  <img src="Assets/readme/ios-keyboard-light.png" width="250" alt="The Nogrammerly keyboard on iPhone, with a chip above the keys that fixes 'Teh' to 'The'.">
  <img src="Assets/readme/ios-editor-light.png" width="250" alt="The Nogrammerly iPhone editor in light mode, with coloured underlines and suggestion cards.">
  <img src="Assets/readme/ios-editor-dark.png" width="250" alt="The same editor in dark mode.">
</p>

<a id="install"></a>

## ⬇️ Install

### 🍎 Mac

1. **[Download Nogrammerly-Installer.dmg](https://github.com/gaurabh-pei/nogrammerly/releases/latest/download/Nogrammerly-Installer.dmg)** (18 MB). The download starts straight away.
2. Open it and drag **Nogrammerly** into **Applications**.
3. Open Nogrammerly from Applications. The app isn't notarized by Apple yet, so the first time, macOS will block it. Go to **System Settings › Privacy & Security**, scroll down and click **Open Anyway**. You only need to do this once.
4. Follow the **Setup** window. It walks you through allowing Accessibility access and shows a live status for each step.

| Requirement | |
|---|---|
| 💻 macOS | 14 Sonoma or later, on Apple silicon |
| 🧠 AI checks & rewrites | macOS 26+ with Apple Intelligence turned on. Without it you still get spelling, grammar and style checks. |
| 🔑 Permission | Accessibility (System Settings › Privacy & Security › Accessibility) |

Open **Settings…** from the editor sidebar or the ✦ menu-bar icon. When the Nogrammerly application menu is available, you can also press `⌘,`.

- Turn **Launch at Login** on or off. macOS may ask you to approve it in Login Items.
- Turn **Everywhere mode** on or off for checks in supported apps.
- Check Accessibility and Apple Intelligence status and open their System Settings pages.
- Show or hide Nogrammerly in the Dock and Command-Tab switcher.
- Check for updates via **Check for Updates…** (from the app menu, the ✦ menu-bar icon, or Settings) and optionally turn on **Check for updates automatically** (powered by [Sparkle](https://sparkle-project.org/), off by default so fresh installs make zero network calls).

Nogrammerly appears in the Dock and Command-Tab by default. The ✦ menu-bar icon remains available when you hide the Dock icon, and the editor still opens on launch. Select **Quit and Reopen** to apply the Dock setting now and discard the current editor text, or **Later** to apply it on your next launch.

### 🪟 Windows (beta)

1. Download the zip for your PC. The download starts straight away.
   - **[Nogrammerly-Windows-x64.zip](https://github.com/gaurabh-pei/nogrammerly/releases/latest/download/Nogrammerly-Windows-x64.zip)** (about 110 MB) for most Intel and AMD PCs.
   - **[Nogrammerly-Windows-arm64.zip](https://github.com/gaurabh-pei/nogrammerly/releases/latest/download/Nogrammerly-Windows-arm64.zip)** (about 110 MB) for Arm PCs, such as Snapdragon Copilot+ PCs.
2. Extract it and double-click **Install.cmd**. If Windows says "Windows protected your PC", click **More info › Run anyway**. The app isn't code-signed yet.
3. Look for the ✦ icon near the clock.

| Requirement | |
|---|---|
| 💻 Windows | Windows 10 (version 2004) or Windows 11, on x64 or Arm |
| 🧠 AI checks & rewrites | A Copilot+ PC, with **Developer Mode** turned on before you run Install.cmd. Without it you still get spelling and style checks. |
| 🔑 Permission | None. It installs for your account only, without admin rights. |

The [Windows guide](windows/README.md) covers setting up the AI, troubleshooting and building from source.

<a id="iphone-install"></a>

### 📱 iPhone and iPad (beta)

It isn't on the App Store yet. You install it yourself and sign it with your own Apple ID, which is free.

**Option A: sideload the ready-made app**

1. **[Download Nogrammerly-iOS-unsigned.ipa](https://github.com/gaurabh-pei/nogrammerly/releases/latest/download/Nogrammerly-iOS-unsigned.ipa)** (3 MB).
2. Install it with a sideloading tool that signs apps with your Apple ID, such as [AltStore](https://altstore.io) or [Sideloadly](https://sideloadly.io) (Mac or Windows). Keep the app extensions turned on, because the keyboard is one.
3. On the iPhone, go to **Settings › General › VPN & Device Management** and trust your Apple ID.
4. Go to **Settings › Apps › Nogrammerly › Keyboards** and turn on **Nogrammerly**. Then, in any app, hold the 🌐 key and choose Nogrammerly.

With a free Apple ID, Apple makes sideloaded apps stop opening after 7 days until you re-sign them (AltStore and Sideloadly can do this for you), and the app and keyboard use 2 of your 10 App IDs a week. On Windows, [iPASide](https://github.com/pwnapplehat/iPASide) can install the app too, but it removes app extensions, so you would get the editor without the keyboard.

**Option B: build it with Xcode**

1. On a Mac with Xcode 26 or later, open `iOS/Nogrammerly.xcodeproj`.
2. Under **Signing & Capabilities**, choose your Apple ID team for both the **NogrammerlyiOS** and **NogrammerlyKeyboard** targets.
3. Connect your iPhone, pick it as the run destination and press **Run**. Then turn the keyboard on as in step 4 above.

| Requirement | |
|---|---|
| 📱 iOS | iOS 26 or later, on iPhone or iPad |
| 🧠 AI checks & rewrites | Apple Intelligence turned on. Without it you still get spelling and style checks (iOS has no built-in grammar checker, so grammar comes from the AI). |
| 🔑 Permission | None. The keyboard runs without Full Access. |

A keyboard can only see the text before the cursor (some apps share only the current paragraph), so fixes apply to what you've just typed. The [iOS guide](iOS/README.md) covers building and testing.

## 🛠️ Build

### Mac

You need the Xcode Command Line Tools (Swift 5.10+). Full Xcode isn't required.

```bash
# One-time: create a self-signed code-signing identity in your login keychain.
# Without it, builds are signed ad hoc and macOS forgets the Accessibility
# permission after every rebuild.
./script/create_signing_identity.sh

./script/build_and_run.sh            # build dist/Nogrammerly.app and launch it
./script/build_and_run.sh --bundle   # build only
./script/build_and_run.sh --logs     # launch and stream logs
./script/create_dmg.sh               # build dist/Nogrammerly-Installer.dmg
./script/release_sparkle.sh          # package dist/Nogrammerly-<version>.zip and dist/appcast.xml
swift test                           # run the engine and app tests (also run by GitHub Actions)
```

For release signing and Sparkle updates, set the optional environment variables:

- `NOGRAMMERLY_SIGN_IDENTITY`: override the default `"Nogrammerly Local Signing"` identity (for example with a `Developer ID Application: …` certificate; hardened runtime and timestamping are enabled automatically for Developer ID identities).
- `SPARKLE_PUBLIC_ED_KEY`: base64 EdDSA public key embedded in `Info.plist` as `SUPublicEDKey`. Generate a keypair once with `.build/artifacts/sparkle/Sparkle/bin/generate_keys` and export the private key (`generate_keys -x sparkle_eddsa.key`, store it in the `SPARKLE_EDDSA_PRIVATE_KEY` GitHub secret, and delete the temp file).
- `SPARKLE_EDDSA_PRIVATE_KEY`: used by `script/release_sparkle.sh` (or read from Keychain when unset) to sign the release zip and generate `dist/appcast.xml`.
- `NOGRAMMERLY_VERSION` / `NOGRAMMERLY_BUILD_NUMBER`: override the bundle short version and build number.

#### Harper checker

[Harper](https://github.com/Automattic/harper) (Apache-2.0) is an open-source grammar checker that runs entirely on your Mac. The downloadable Mac app includes it from version 1.5. To build it yourself, opt in as below. Building with it bundles the pinned `harper-ls` release (about 59 MB) as a helper. The pinned build is Apple Silicon only (`aarch64-apple-darwin`), so bundle it on and for Apple Silicon Macs; on an Intel Mac, build without it and the app uses Apple's checker as before. Harper then replaces Apple's spelling and grammar checker as the main source of underlines, and Nogrammerly's own phrase rules and the on-device AI keep running as before.

```bash
NOGRAMMERLY_BUNDLE_HARPER=1 ./script/build_and_run.sh   # downloads and verifies harper-ls, then bundles it
./script/fetch_harper_ls.sh                             # fetch only (used by the tests and CI)
```

Run-time switches (quit and reopen the app after changing them):

```bash
defaults write com.nogrammerly.app NogrammerlyEngine apple          # back to Apple's checker
defaults write com.nogrammerly.app NogrammerlyAppleSecondary -bool YES  # also merge Apple's results behind Harper's
defaults delete com.nogrammerly.app NogrammerlyEngine                # undo
```

When you start the binary directly (`dist/Nogrammerly.app/Contents/MacOS/Nogrammerly`), the environment variables `NOGRAMMERLY_ENGINE=apple`, `NOGRAMMERLY_APPLE_SECONDARY=1` and `HARPER_LS_PATH=/path/to/harper-ls` work too. `open` and the Dock don't pass the shell environment to apps. The sidebar always says which checker is active. Without the build flag, nothing changes.

The icon is generated from `Assets/Nogrammerly-icon.png` (a 1024×1024 image with square edges that fills the whole canvas). `script/create_icon.sh` masks it to the macOS rounded-square shape and builds the `.icns`.

### iPhone and iPad

The iOS app and keyboard are in [`iOS/`](iOS/README.md). They need full Xcode 26+. The Xcode project is generated from `iOS/project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`, then `cd iOS && xcodegen`). The generated project is committed, so you only need XcodeGen when you change `project.yml`.

### Windows

The Windows app is C# on .NET 10, in [`windows/`](windows/README.md#build-from-source). You need Windows to build it. GitHub Actions builds and tests it on every push.

<a id="how-it-works"></a>

## ⚙️ How it works

Nogrammerly works the way system-wide checkers like Grammarly Desktop do. Every step runs on your computer.

```mermaid
flowchart LR
    s1(["⌨️ You type<br/>in any app"]) --> s2["👀 Read<br/>the focused text field"]
    s2 --> s3["🧠 Analyse<br/>spelling · rules · on-device AI"]
    s3 --> s4["〰️ Draw<br/>coloured underlines"]
    s4 --> s5["🖱️ Right-click<br/>an underline"]
    s5 --> s6(["✅ Replace<br/>and ⌘Z still works"])

    classDef you fill:#ede9fe,stroke:#7c5cff,stroke-width:2px,color:#1f2340
    classDef reading fill:#dbeafe,stroke:#3b82f6,stroke-width:2px,color:#1f2340
    classDef thinking fill:#fae8ff,stroke:#a855f7,stroke-width:2px,color:#1f2340
    classDef drawing fill:#ffedd5,stroke:#f59e0b,stroke-width:2px,color:#1f2340
    classDef acting fill:#fee2e2,stroke:#e5484d,stroke-width:2px,color:#1f2340
    classDef done fill:#dcfce7,stroke:#16a34a,stroke-width:2px,color:#1f2340
    class s1 you
    class s2 reading
    class s3 thinking
    class s4 drawing
    class s5 acting
    class s6 done
```

Here is the Mac version; the Windows version follows the same steps with Windows APIs (see the table below).

1. **👀 Read.** It uses the macOS Accessibility API to find the focused text element and read its value and selection. For Electron apps such as Slack, it sets `AXManualAccessibility` so their text fields become readable. Password fields are always skipped.
2. **🧠 Analyse.** `NSSpellChecker` handles spelling and grammar, phrase rules catch wordiness and hedging, and Apple's on-device language model does contextual proofreading. AI results are cached per paragraph and debounced while you type.
3. **〰️ Draw.** It asks the app where each issue is on screen (`AXBoundsForRange`) and draws underlines in a transparent overlay panel that lets clicks pass through.
4. **🖱️ Interact.** A session event tap picks up right-clicks that land on an underline, and only those; every other click passes through to the app.
5. **✅ Replace.** It selects the issue's range and writes the replacement text through the Accessibility API, so undo (⌘Z) works. If an app ignores that, it falls back to pasting and then restores your clipboard.

What happens when you pick a suggestion:

```mermaid
sequenceDiagram
    autonumber
    actor You
    participant App as Slack, Mail, Notes…
    participant N as ✦ Nogrammerly
    You->>App: type a message
    N->>App: read the focused field (Accessibility)
    N->>N: check spelling, rules and on-device AI
    N-->>You: draw underlines over the text
    You->>N: right-click an underline, choose Replace
    N->>App: select the range and write the fix
    App-->>You: text is fixed and ⌘Z still works
```

| Step | 🍎 Mac | 🪟 Windows | 📱 iPhone/iPad |
|---|---|---|---|
| 👀 Read the text you're typing | Accessibility API | UI Automation | Keyboard extension (text before the cursor) |
| 🔤 Spelling | `NSSpellChecker` | Windows Spell Checking API | `UITextChecker` |
| 🧠 AI proofreading & rewrites | Apple Foundation Models | Phi Silica (Windows App SDK) | Apple Foundation Models |
| 🖱️ Show fixes | Underlines, right-click menu, field button | Underlines, right-click menu, field button | Chips above the keys |
| ✅ Replace text | Accessibility API, then paste | Select with UI Automation, then type | Delete back to the mistake, then retype |

The Mac and iOS apps share one engine, the `NogrammerlyCore` Swift package library.

| File | Responsibility |
|---|---|
| `Sources/Nogrammerly/SystemWritingAssistant.swift` | Cross-app monitoring, overlay underlines, right-click menu, field button, text replacement |
| `Sources/NogrammerlyCore/WritingEngine.swift` | Spelling, grammar and style rules; merging suggestions (shared by Mac and iOS) |
| `Sources/NogrammerlyCore/AIWriter.swift` | On-device Foundation Models proofreading and rewrites (shared by Mac and iOS) |
| `Sources/NogrammerlyCore/ContextEdit.swift` | How the iOS keyboard applies a fix using only delete and type |
| `Sources/Nogrammerly/SetupWindowController.swift` | First-run setup guide with live status |
| `Sources/Nogrammerly/AppDelegate.swift` | App lifecycle, menus, built-in editor window |
| `script/` | Build, signing, icon, and DMG scripts |
| `iOS/App/` | iPhone and iPad editor app (SwiftUI) |
| `iOS/Keyboard/` | The Nogrammerly keyboard extension: keys, suggestion chips, rewrite panel |
| `windows/` | The Windows app ([details](windows/README.md#build-from-source)) |

## 🩺 Troubleshooting

These are for the Mac. For Windows, see the [Windows guide](windows/README.md#troubleshooting).

- **Accessibility is switched on but Setup still shows it amber.** macOS ties the approval to the exact signed build. Click **Reset & Ask Again** in the Setup window and switch Nogrammerly on again. With the stable signing identity this is only needed once.
- **No underlines in one app.** Some apps don't report where their text is on screen. The field button and the ✦ menu-bar icon still list and apply every suggestion.
- **Grammarly or another checker is installed.** Their underlines may overlap with Nogrammerly's. Turn one of them off.
- **AI suggestions are missing.** Make sure Apple Intelligence is turned on and has finished downloading.

## 🗑️ Uninstall

**Mac:** quit Nogrammerly from the ✦ menu. Drag it from Applications to the Bin, then remove it from System Settings › Privacy & Security › Accessibility.

**Windows:** double-click **Uninstall.cmd** in the folder you extracted.

---

<p align="center">Nogrammerly is an independent open-source project. It is not affiliated with, endorsed by or connected to Grammarly, Inc.<br>
If it saves you a subscription, please ⭐ <b>star the repo</b>. It helps other people find it.</p>
