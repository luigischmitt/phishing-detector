# OCR metrics (layer 4)

Measured by `VisionTextRecognizerTests` on an in-memory 1200 × 300 px image of a five-line phishing "PDF"
(28 pt system font), Apple Silicon, macOS 26 SDK, Xcode test run. No screen capture involved.

| Recognition level | Time | Lines | Link read correctly |
|---|---|---|---|
| `.accurate` | 0.26–0.28 s | 5 / 5 | yes: `http://itau.com.br.verifica-pix.ru/liberar` |
| `.fast` | 0.02 s (first run 0.39 s, model load) | 5 / 5 | **no**: `http:Ilitau.com.br.verifica-pix.rulliberar` |

**Decision:** the app uses `.accurate`. `.fast` is 10× quicker but reads `//` as `Il` and `/` as `l`, which
breaks exactly the part that matters (the link). `.accurate` sits inside the 0.1–0.3 s goal from the issue.
Language correction is off for both, because it "fixes" lookalike domains into real words.

OCR only runs when all of these hold, so the cost above is paid rarely:

1. Screen Recording is granted (checked with `CGPreflightScreenCaptureAccess`, which never prompts).
2. The front app isn't a browser, Mail, a password manager, System Settings or this app.
3. Its window exposes fewer than 80 characters through Accessibility.
4. A window or title change happened 1 s ago with no change since (debounce).
5. A 16 × 16 thumbnail of the window differs from the previous one by more than 6 of 256 bits.

## Manual verification pending

- Time of a real `SCScreenshotManager` capture of a Preview window (capture step, before OCR).
- A phishing PDF opened in Preview triggers the alert.
