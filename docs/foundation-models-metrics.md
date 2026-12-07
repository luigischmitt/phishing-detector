# Foundation Models (layer 5)

The on-device model (`SystemLanguageModel`, Apple Intelligence) only judges **gray cases**: emails or OCR
text whose heuristic score is between 0.3 and the phishing threshold (0.7). Clear cases never reach it.

## How it's used

- **Input:** `ModelPrompt.excerpt`: sender, subject, the first 600 characters of the body, up to 5 links
  (120 characters each, with their visible text) and what the heuristics noticed. Never the whole email.
- **Output:** `@Generable PhishingVerdict { risk, impersonatedBrand, reason }`, temperature 0, at most 120 tokens.
- **Queue:** one call at a time; while one runs, a newer request replaces the waiting one. 8 s timeout.
- **Without Apple Intelligence** (`availability != .available`) or on timeout/error: the heuristics decide alone,
  and words alone never alert. Nothing breaks.
- **On-device only:** the SDK also offers `PrivateCloudComputeLanguageModel`; it is not used, because screen
  content must never leave the Mac. A test guards this.

## Accuracy and latency on `datasets/emails.jsonl`

Not measured yet: the evaluation needs a Mac with Apple Intelligence and runs the real model, so it's opt-in.

```bash
PD_EVALUATE_MODEL=1 xcodebuild -project PhishingDetector.xcodeproj -scheme PhishingDetector test \
  -destination 'platform=macOS' -only-testing:PhishingDetectorTests/ModelEvaluationTests
```

It prints, per email, the model's verdict, the combined decision and the latency, then:

| Metric | Result |
|---|---|
| Model alone: right / 20 | _pending_ |
| Model alone: false alarms / 10 legit | _pending_ |
| Heuristics + model (gray only): right / 20 | _pending_ |
| Heuristics + model: false alarms | _pending_ (test fails if > 0) |
| Latency median / max | _pending_ |

For comparison, heuristics alone: 10/10 phishing caught, 0/10 false alarms, 3 sent to the model.
