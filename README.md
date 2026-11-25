<p align="center">
  <img src="assets/fish.png" width="220" alt="Phishing Detector mascot: a hand-drawn blue fish">
</p>

<h1 align="center">Phishing Detector</h1>

<p align="center">A little fish that watches your screen and warns you when something smells phishy.</p>

---

Phishing Detector is a native macOS app, written in Swift, that runs quietly in the menu bar. It watches what shows up on your screen, such as URLs in the browser and, later, emails. When something looks like phishing, our blue fish pops up in the corner of the screen and explains why in plain language.

- **Native:** Swift + SwiftUI, built for macOS 26 on Apple Silicon.
- **Private:** everything runs on-device. Nothing on your screen leaves your computer.
- **Free:** it only uses Apple frameworks and free data sources.
- **Lightweight:** it waits for events instead of constantly scanning, so CPU usage stays near zero while idle.

> **Status:** planning. No app code yet.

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

## Roadmap

```mermaid
flowchart LR
    F0["Phase 0 · Research<br/>Screenpipe, Vision,<br/>Foundation Models, dataset"]
    F1["Phase 1 · MVP<br/>Browser URL<br/>+ heuristics + 🐟"]
    F2["Phase 2 · Blocklists<br/>local feeds, lookup &lt; 1 ms"]
    F3["Phase 3 · Email & OCR<br/>Accessibility, Vision,<br/>Foundation Models"]
    F0 --> F1 --> F2 --> F3
```
