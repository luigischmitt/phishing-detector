# Phishing Detector

Native macOS menu bar app (Swift/SwiftUI, macOS 26 on Apple Silicon) that watches the screen for suspicious URLs and emails and shows a blue fish mascot explaining why. See `README.md` for the detection flow and roadmap, and the GitHub milestones/issues for the current phase.

## Hard constraints

- **On-device only.** Screen content never leaves the computer: no telemetry, no cloud APIs for analysis, and no network calls with user data. Two exceptions, neither carrying screen content:
  - Downloading public phishing feeds (only the lists come in; nothing about the user goes out).
  - Google Safe Browsing, **opt-in** and off by default, with the user's own API key. It may only send 4-byte hash prefixes (never URLs), and only after a local prefix match. Keep it that way and keep explaining it in the UI.
- **Zero cost.** No paid services or dependencies.
- **Lightweight.** Near 0% CPU when idle. Cheap checks run on every event; expensive ones (OCR, Foundation Models) only when earlier layers are unsure.
- **Privacy in logs.** Never log full URLs, window text or email content outside debug builds.

## Language

- Everything is in **English**: code, comments, docstrings, commit messages, PRs, docs and the app's UI strings (kept in `App/Resources/Localizable.xcstrings`, source language `en`).
- Exception: dataset *content* (e.g. the Brazilian Portuguese sample emails in `datasets/`), since it represents what Brazilian users receive.
- Keep UI copy short, friendly and jargon-free; the fish has a light, playful voice.

## Workflow

- One issue per branch and per PR; the PR body says `Closes #N`. Keep PRs small and focused.
- Never commit to `main` directly.
- Commit messages: short imperative subject line, with a body when the *why* isn't obvious.
- Prefer small, pure, testable Swift functions for heuristics; keep OS integration (Accessibility, AppleScript, NSPanel) behind thin wrappers so the logic can be unit-tested.
- Test heuristics against `datasets/`. Don't change a dataset's labels to make a test pass.

## Datasets

- Check each source's terms of use before committing data, and record origin, collection date and terms in `datasets/README.md`.
- `datasets/phishing_openphish.jsonl` comes from the OpenPhish community feed (research use only). Remove it before making the repository public.
- Phishing URLs are real and may be live. Never open them in a browser or fetch them from code.
- Never commit real personal data, credentials or tokens.

## Scripts

- Python helper scripts use the standard library only, with type hints and a module docstring explaining usage. Run with `python3 -I`.
