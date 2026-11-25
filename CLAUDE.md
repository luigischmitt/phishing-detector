# Phishing Detector

Native macOS menu bar app (Swift/SwiftUI, macOS 26 on Apple Silicon) that watches the screen for suspicious URLs and emails and shows a blue fish mascot explaining why. See `README.md` for the detection flow and roadmap, and the GitHub milestones/issues for the current phase.

## Hard constraints

- **On-device only.** Screen content never leaves the computer: no network calls with user data, no telemetry, no cloud APIs.
- **Zero cost.** No paid services or dependencies.
- **Lightweight.** Near 0% CPU when idle. Cheap checks run on every event; expensive ones (OCR, Foundation Models) only when earlier layers are unsure.
- **Privacy in logs.** Never log full URLs, window text or email content outside debug builds.

## Language

- All code, identifiers, comments, docstrings, commit messages, PR titles/descriptions and docs are in **English**.
- Exception: dataset *content* (e.g. Brazilian Portuguese sample emails in `datasets/`) and user-facing app strings, which target Brazilian users. Put UI strings in a localizable catalog, not inline.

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
