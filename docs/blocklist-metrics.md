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
