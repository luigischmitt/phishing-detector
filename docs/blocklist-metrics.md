# Blocklist lookup (issue #17)

Measured by `BlocklistBenchmarkTests` (`swift test` in `Packages/Detection`, debug build, Apple Silicon) on
synthetic data sized like the real feeds: **150,000 domains + 50,000 URLs**, all under the reserved `.invalid`
TLD. 2,000 probes, half hits (with subdomains, so the parent-domain walk runs) and half misses.

| | Build | Per lookup | RAM |
|---|---|---|---|
| `BlocklistIndex` (two Swift `Set`s/dictionaries) | 0.24 s | **12 µs** | ~20 MB (estimate) |
| SQLite, in memory, `WITHOUT ROWID` primary key | 0.22 s | 5 µs | not measured |

Both are ~100× under the 1 ms goal. The SQLite probe only did the domain/parent queries; the `Set` lookup also
normalizes the URL with `URLComponents` and splits the host with the Public Suffix List, which is most of its time.

**Decision:** keep the in-memory sets. Lookup time doesn't separate the two at this scale, and the sets need no
database file, schema, migration or C API, and rebuild from the downloaded feeds in a quarter of a second. RAM
sits at the low end of the issue's 20–50 MB budget, so no Bloom filter is needed.

The index is built lazily on first use and rebuilt after each feed update that brought new content.

## Manual verification pending

- Real RAM of the app with the real feeds loaded (Instruments → Allocations), to replace the estimate.

# Blocklist in the risk score (issue #18)

A URL on a list gets the `blocklisted` signal (weight 0.95, so phishing on its own), followed by the heuristics'
reasons. The allowlist is still checked first. Email links go through the same check.

Measured by `DatasetTests.blocklistGainOverHeuristics` on `datasets/`. Checking the dataset against a list made
from itself would score 100% by construction, so it simulates a feed downloaded earlier: every other OpenPhish
URL (and its host) goes into the index, and the other half is measured.

| | Heuristics only | Heuristics + blocklist |
|---|---|---|
| Phishing URLs already on the list (150) | 5 | **150** |
| Phishing URLs the list never saw (150) | 3 | **13** (same domain as a listed one) |
| Legitimate sites flagged (366) | 0 | **0** |

Heuristics catch the obvious fakes (brand lookalikes, deceptive subdomains); most real phishing in the feed has
none of that and is only caught once someone has reported it. The two layers complement each other.
