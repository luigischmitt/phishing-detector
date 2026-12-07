<p align="center">
  <img src="assets/fish.png" width="220" alt="Phishing Detector mascot: a hand-drawn blue fish">
</p>

<h1 align="center">Phishing Detector</h1>

<p align="center">A little fish that watches your screen and warns you when something smells phishy.</p>

---

Phishing Detector is a native macOS app, written in Swift, that runs quietly in the menu bar. It watches what shows up on your screen, such as URLs in the browser and, later, emails. When something looks like phishing, our blue fish pops up in the corner of the screen and explains why in plain language.
## How it works

Detection happens in layers. The cheap checks run on every event, and the expensive ones only run when the earlier layers aren't sure.

```mermaid
flowchart TD
    subgraph Triggers["1 · Event trigger (NSWorkspace / AXObserver)"]
        E1[Frontmost app changed]
        E2[Window title changed]
    end

    subgraph Reading["2 · Read without OCR"]
        L1["Active tab URL<br/>(AppleScript: Safari / Chrome)"]
        L2["Window text<br/>(Accessibility API)"]
    end

    subgraph Analysis["3 · Heuristics + lists (pure Swift)"]
        H1[Brand impersonation]
        H2[Punycode / homographs]
        H3[Deceptive subdomain]
        H4[Typosquatting]
        H5[Raw IP / HTTP / risky TLD]
        BL[(Local blocklists<br/>OpenPhish, PhishTank…)]
        AL[(User allowlist)]
    end

    OCR["4 · OCR (ScreenCaptureKit + Vision)<br/>only when no accessible text"]
    LLM["5 · Foundation Models<br/>@Generable verdict"]
    Score{Risk score}
    OK([Ignore, keep waiting])
    Fish["6 · 🐟 Fish mascot pops up<br/>NSPanel in screen corner"]
    Btn1[Got it]
    Btn2[This is safe]

    E1 --> L1
    E2 --> L1
    E2 --> L2
    L2 -. no text .-> OCR
    OCR --> Analysis
    L1 --> Analysis
    L2 --> Analysis
    Analysis --> Score
    Score -- low --> OK
    Score -- unsure --> LLM
    LLM --> Score
    Score -- high --> Fish
    Fish --> Btn1
    Fish --> Btn2
    Btn2 --> AL

    classDef mvp fill:#E3EAFB,stroke:#2C55C9,color:#142033
    classDef later fill:#F2F4F7,stroke:#9AA3B2,stroke-dasharray:4 3,color:#5A6578
    class E1,E2,L1,H1,H2,H3,H4,H5,AL,Score,OK,Fish,Btn1,Btn2 mvp
    class L2,OCR,LLM,BL later
```

Blue nodes are the MVP. Dashed gray nodes come in later phases.

## Getting started

Requirements: macOS 26 on Apple Silicon, Xcode 26 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
xcodegen generate            # creates PhishingDetector.xcodeproj from project.yml (not committed)
open PhishingDetector.xcodeproj
```

Press Run (⌘R) in Xcode. The app shows up only in the menu bar (a fish icon), with no Dock icon.

Run the tests:

```bash
cd Packages/Detection && swift test                      # detection package, no Xcode needed
xcodebuild -project PhishingDetector.xcodeproj -scheme PhishingDetector test   # app tests
```

### Installing a copy for everyday use

```bash
scripts/install.sh   # Release build, installed in /Applications
```

The installed copy keeps its permissions until you install a new version. It doesn't print debug logs; use Xcode for that, and don't run both at once.

### Permissions

On first launch the app opens a window that explains and requests Accessibility and Automation (Safari / Chrome). Until they are granted the fish stays asleep and nothing is watched. Reopen the window any time from the menu ("Permissões…").

By default the app is signed ad hoc, so macOS treats each rebuild as a new app and forgets its permissions. To keep them across rebuilds, sign with your own (free) Apple Development certificate: add your Apple ID in Xcode → Settings → Accounts, then create `Config/Signing.local.xcconfig` (git-ignored):

```
DEVELOPMENT_TEAM = ABCDE12345
CODE_SIGN_IDENTITY = Apple Development
```

After switching, reset the old grants once with `tccutil reset All dev.luigischmitt.PhishingDetector`. When macOS asks to "Quit & Reopen" after granting Screen Recording, choose "Later" and rerun from Xcode, so the debugger stays attached.

To see the first-run window again:

```bash
defaults delete dev.luigischmitt.PhishingDetector
```

### Browser URL monitor

While the fish is awake and Safari or Chrome is in front, `App/Monitoring` emits one event per URL change (`AsyncStream<BrowserURLEvent>`). Debug builds print each one to the Xcode console as `[monitor] Safari: https://…`; release builds never log URLs. Nothing runs while another app is in front.

### The fish

When a page is judged suspicious or phishing, `App/Mascot` swims the fish in from the top-right corner of the screen you're working on, with a bubble that explains why. It never takes focus, shows over full-screen apps and on every Space, stays 15 s (paused while the mouse is over it) and doesn't repeat for the same URL in a session. "This is safe" trusts the whole site (its registrable domain) for good: trusted sites are skipped before the heuristics even run. Try it from the menu ("Test alert") or, in debug builds, by launching with `-test-alert`.

### Email heuristics

`EmailEngine` (in `Packages/Detection`) scores an email's text: every link goes through the URL engine, and it also checks the sender's domain against the brand the email claims to be, links whose text shows one site but open another, and the usual scam script (threat to block an account, rush, password or card request, prize, fee). Sentences with a negation ("we never ask for your password") don't count. Words alone never reach "phishing"; gray cases are flagged `needsSecondOpinion` for the on-device model. On `datasets/emails.jsonl`: 10/10 phishing caught, 0/10 legitimate emails flagged, 3 sent to the model.

### Email reader

While Mail.app is in front, or Safari/Chrome shows Gmail (window title ending in " - Gmail"), `App/Monitoring/Email` reads the open email through Accessibility: static text and links (with their visible text), skipping toolbars, buttons and Mail's mailbox and message lists. It reacts to window and content changes (debounced 700 ms), stops at 5,000 nodes or 20,000 characters, and skips re-reading when the text didn't change. The text goes to `EmailEngine`; the fish only shows up when a link, the sender or a link's text is to blame, since an inbox list full of subjects could otherwise trip it. Text-only cases wait for the on-device model (#23). `demo/fake-gmail-pix.html` is a fictional email whose tab title mimics Gmail, for demos without a real inbox.

### OCR fallback

For windows that expose almost no text through Accessibility (a PDF or image in Preview, some apps), `App/Monitoring/OCR` captures only the front window with ScreenCaptureKit and reads it with Vision (`.accurate`, pt-BR and en-US, no language correction). It runs only with Screen Recording granted (optional, offered in the permissions window and never requested on its own), never on browsers, Mail, password managers or System Settings, and only when a 16×16 thumbnail shows the window changed. The text goes through `EmailEngine`. Timings are in `docs/ocr-metrics.md`.

### On-device model (layer 5)

When the email or OCR heuristics land in the gray zone, `App/Judge` asks Apple Intelligence's on-device model (`SystemLanguageModel`, never Private Cloud Compute) for a typed verdict with a one-sentence reason, which the fish shows first. Only a short excerpt is sent (sender, subject, first lines, links), one request at a time, with an 8 s timeout. Without Apple Intelligence the app keeps working on layers 1–4. Evaluation steps and results: `docs/foundation-models-metrics.md`.

### Phishing lists

`FeedUpdater` (in `Packages/Detection`) keeps local copies of public phishing lists in `~/Library/Application Support/PhishingDetector/Blocklists`: the OpenPhish community feed, URLhaus (online URLs) and Phishing.Database (active domains). PhishTank needs an account and a key, so it's not included. The app checks shortly after launch and then about every 6 hours (`NSBackgroundActivityScheduler`), sending ETag / If-Modified-Since so an unchanged list isn't downloaded again. A failed download keeps the last good copy. Only the lists are downloaded: the sites you visit are never sent anywhere. The menu shows when the lists were last updated. The lists are loaded into an in-memory index (`BlocklistIndex`, ~12 µs per lookup) and checked together with the heuristics: a page or email link on a list is phishing, and the fish says which list (for example "This address is on a public phishing list (OpenPhish)."). Sites you marked as safe are still skipped first.

### Google Safe Browsing (optional)

Off by default; with it off the app never contacts Google. This is one of the two network exceptions allowed by `CLAUDE.md`. Under the menu's "Google Safe Browsing…", you can turn it on with your own API key (free for non-commercial use, stored in the Keychain). It uses the v5 API in local-list mode: the `se-4b` list of 4-byte SHA-256 prefixes is downloaded and kept on the Mac (Rice-decoded, checksum-verified, refreshed at the server's pace), and each URL is hashed locally. Only when a prefix matches, that **4-byte prefix** (never the URL) is sent to `hashes:search` to confirm. It only runs when the local layers found nothing, and any error means "not flagged". Google does see your IP address on those calls.

### History and trusted sites

Alerts and trusted sites are kept with SwiftData in `~/Library/Application Support/PhishingDetector/History.store`. Only the host is stored, never the full URL, and private Chrome tabs are never recorded. The last 500 alerts show in the menu's "History…" window, with what you did about each one; the "Trusted sites" tab lets you remove a site from the allowlist. In debug builds, `-show-history` opens the window at launch.

### Layout

| Path | What |
|---|---|
| `App/` | The SwiftUI app target: menu bar entry point, app state, `Permissions/` and `Onboarding/`. `Monitoring/` (browser URL monitor), `Mascot/` (the fish), `Storage/` (SwiftData allowlist and history) and `History/` (its window) |
| `Packages/Detection/` | Local Swift package with the detection logic. Pure Swift, no AppKit, so it builds and tests fast |
| `project.yml` | XcodeGen definition: Info.plist keys, entitlements (sandbox off, Apple Events on) and Hardened Runtime. Edit this instead of the generated `.xcodeproj`; entitlements are generated from it |
| `datasets/` | Labeled URLs and emails for testing |
