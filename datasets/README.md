# Datasets

A fixed, labeled set used to test the heuristics and models across all phases (issue #8).
JSONL format, one item per line: `input`, `label` (`phishing` | `legit`), `source`, `collected_at`.

| File | Items | Label | Origin |
|---|---|---|---|
| `phishing_openphish.jsonl` | 300 | phishing | OpenPhish community feed |
| `legit_tranco.jsonl` | 300 | legit | Top 300 of Tranco list `46YLX` |
| `legit_br.jsonl` | 66 | legit | Hand-picked Brazilian banks, shops, government, telecom and media sites |
| `emails.jsonl` | 20 | 10 phishing / 10 legit | Handwritten, fictional, in Brazilian Portuguese |

Totals: 300 phishing URLs and 366 legitimate ones (required minimum: 200 of each).

## Sources and terms of use

- **OpenPhish community feed** (<https://openphish.com/feed.txt>), collected on **2026-11-24**.
  The [terms](https://openphish.com/terms.html) allow academic, independent or personal research and forbid commercial use.
  They say nothing about redistribution. **Before making this repository public, remove `phishing_openphish.jsonl`** (or replace it with an openly licensed source) and keep only the script, which downloads the feed again.
  Phishing dies fast: many of these URLs will already be offline, so the collection date is what matters.
- **Tranco** (<https://tranco-list.eu>), list `46YLX` (generated 2026-11-21), collected on **2026-11-24**.
  A free ranking for research use, pinned by list ID so it is reproducible. Cite: Le Pochat et al., *Tranco: A Research-Oriented Top Sites Ranking Hardened Against Manipulation*, NDSS 2019.
- **`legit_br.jsonl`**: public URLs of well-known sites, chosen by hand. No third-party data involved.
- **`emails.jsonl`**: synthetic texts written for this project, with no real personal data. Domains in the phishing emails are made up. They stay in Portuguese on purpose, since the target users are Brazilian.

## Feeds the app downloads (issue #16)

These aren't committed; the app keeps its own copy in `~/Library/Application Support/PhishingDetector/Blocklists`, refreshed at most every 6 hours per feed with conditional requests.

| Feed | URL | Terms |
|---|---|---|
| OpenPhish community | `https://openphish.com/feed.txt` | Free for non-commercial use ([terms](https://openphish.com/terms.html)) |
| URLhaus (online URLs) | `https://urlhaus.abuse.ch/downloads/text_online/` | CC0; abuse.ch asks clients not to poll more than every 5 minutes ([terms](https://urlhaus.abuse.ch/api/#tos)) |
| Phishing.Database (active domains) | `https://raw.githubusercontent.com/Phishing-Database/Phishing.Database/master/phishing-domains-ACTIVE.txt` | MIT ([repo](https://github.com/Phishing-Database/Phishing.Database)) |
| PhishTank | — | Not used: downloads need an account and an application key |

## Caveats

- The phishing URLs are **real and may still be live**. Do not open them in a browser; the dataset is for text analysis only.
- Tranco only provides domains, so its legitimate URLs are just `https://domain/`. The ones in `legit_br.jsonl` include some paths. Real phishing URLs tend to have long paths, which biases any length-based heuristic under evaluation.
- Tranco includes infrastructure domains (CDNs, DNS) that a user would never type.

## Rebuild / update

```bash
python3 datasets/build_dataset.py            # regenerates phishing_openphish.jsonl and legit_tranco.jsonl
```

Standard library only. `legit_br.jsonl` and `emails.jsonl` are edited by hand. Downloading feeds automatically inside the app is Phase 2.
