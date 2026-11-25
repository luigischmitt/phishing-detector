# Detection

Pure Swift (no AppKit), no network. Scores a URL from the URL alone.

```swift
let result = assess(url: url)           // RiskAssessment { score: 0...1, reasons }
result.verdict()                        // .safe / .suspicious / .phishing
```

Run the tests: `swift test`. They include a run over `datasets/` that prints accuracy, false positives and false negatives.

## Signals and weights

Weights combine as independent chances: `score = 1 − Π(1 − weight)`. Strong signals can alert alone; weak ones only add up with others.

| Signal | Weight | Example |
|---|---|---|
| Lookalike brand (confusable letters, `paypa1`) | 0.80 | `аpple.com` (Cyrillic "а") |
| Brand's domain inside a subdomain | 0.80 | `itau.com.br.verifica.ru` |
| Brand name on someone else's domain | 0.75 | `nubank-cliente.com`, `mercadolivre.cm.br` |
| Typosquatting (1 edit, names of 6+ letters) | 0.65 | `mercadolvre.com` |
| Raw IP address | 0.50 | `http://185.23.41.7/login` |
| Mixed alphabets | 0.40 | Latin + Cyrillic in one label |
| Brand name only in a subdomain | 0.40 | `itau.verifica.ru` |
| Punycode (`xn--`) | 0.30 | legitimate IDNs exist |
| Link shortener | 0.20 | `bit.ly` |
| Unusual port | 0.15 | `:8443` |
| Risky TLD | 0.15 | `.tk`, `.xyz` |
| No TLS | 0.10 | `http://` |

Default thresholds (`RiskThresholds`): `suspicious` ≥ 0.5, `phishing` ≥ 0.7. They are conservative on purpose: a false alarm costs more than a miss.

## Precision first, recall second

On the datasets there are **0 false positives** (366 legitimate URLs), and a low recall on the OpenPhish sample (about 3%). That sample is dominated by free-hosting subdomains with no brand in the address, which URL heuristics can't judge. That is what the downloaded blocklists of Phase 2 are for.

## Brands

`Brands.swift` lists the brands (Brazilian and global) with their official domains. A false alarm on a real site usually means an official domain is missing there: add it and a test.

## Public Suffix List

`Resources/public_suffix_list.dat` is the [Public Suffix List](https://publicsuffix.org), fetched on 2026-11-25 (MPL-2.0, license text in the file header). Refresh it by downloading <https://publicsuffix.org/list/public_suffix_list.dat> over the same path.
