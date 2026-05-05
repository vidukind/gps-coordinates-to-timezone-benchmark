# GPS-to-Timezone Benchmark

Benchmarks Java libraries that resolve a (latitude, longitude) coordinate to an IANA timezone identifier. Measures startup time, per-lookup latency (cold and warm), heap usage, and geographic accuracy across a set of edge-case coordinates.

## Libraries

| Library | Maven group | Versions tested |
|---------|-------------|-----------------|
| [timeshape](https://github.com/RomanIakovlev/timeshape) | `net.iakovlev` | 2025b.28, 2023b.19 |
| [timezonemap](https://github.com/dustin-johnson/timezonemap) | `us.dustinj.timezonemap` | 4.5 |
| [LatLongToTimezoneMaven](https://github.com/moodysalem/LatLongToTimezoneMaven) | `com.moodysalem` | 1.2 |
| [geotimezone](https://github.com/bfsmith/geotimezone) | `com.github.bfsmith` | 1.0.3 |

## Strategies

Each strategy is a `(library, region)` pair. Region-restricted strategies load a smaller dataset and only support coordinates within their bounding box.

| Strategy | Library | Bounding box |
|----------|---------|--------------|
| `timeshape-world` | timeshape | whole globe |
| `timeshape-eurasia` | timeshape | lat −10…72, lon −25…180 |
| `timeshape-eu-ea` | timeshape | lat 20…72, lon −25…145 |
| `timezonemap-world` | timezonemap | whole globe |
| `timezonemap-eurasia` | timezonemap | lat −10…72, lon −25…180 |
| `latlongtotimezone-world` | LatLongToTimezoneMaven | whole globe |
| `geotimezone-world` | geotimezone | whole globe |

> `timezonemap-eu-ea` is omitted: `TimeZoneMap.forRegion()` exhibits a pathological multi-hour initialisation for that bounding box.

## How to run

```powershell
.\run-benchmark.ps1
```

Prerequisites: JDK 11 and Maven under `.tools\` (installed by `.\bootstrap-tools.ps1`), or system-wide `java`/`mvn` on `PATH`.

The script compiles the project, downloads versioned JARs into `target\versioned\`, runs each strategy in a separate JVM process, and writes `benchmark-results.csv`.

Optional parameter: `-PollMilliseconds 50` to increase memory sampling frequency (default 100 ms).

---

## CSV column reference

### Identity

| Column | Description |
|--------|-------------|
| `strategy` | Strategy name, e.g. `timeshape-world` |
| `version` | Library version, e.g. `2025b.28` |
| `jar_size_mb` | Total size on disk of the library's JAR file(s), in MB |

---

### Startup

| Column | How it is calculated |
|--------|----------------------|
| `init_ms` | Wall time of `strategy.initialize()`, measured with `System.nanoTime()`, rounded to ms. For timeshape and timezonemap this includes decompressing and indexing the timezone geometry dataset. |
| `cleanup_ms` | Wall time of `strategy.cleanup()`. Usually near zero; present for completeness. |

---

### Latency

Two measurement phases run on the same 20 edge-case coordinates used for per-case status columns.

#### Cold phase (one pass, JIT not yet warm)

| Column | How it is calculated |
|--------|----------------------|
| `cold_avg_us` | Single pass immediately after `initialize()`. Total nanoseconds divided by the number of non-skipped cases, converted to µs. This is the realistic first-call latency: the JVM has not yet compiled the lookup hot path. |
| `lookup_total_ms` | Total nanoseconds of the cold pass converted to ms. |

#### Warm phase (after JIT compilation)

After the cold pass, the runner executes **50 warm-up rounds** (results discarded, JIT compiles the hot path), then **100 measurement rounds** where each individual `lookup()` call is timed with `System.nanoTime()`. This produces up to `100 × attended_cases` timing samples, sorted to compute percentiles.

| Column | How it is calculated |
|--------|----------------------|
| `warm_avg_us` | Mean of all warm timing samples, in µs |
| `warm_p50_us` | 50th percentile (median) of warm timings, in µs |
| `warm_p95_us` | 95th percentile of warm timings, in µs |
| `warm_p99_us` | 99th percentile of warm timings, in µs |

Percentile formula: `sorted[ceil(p/100 × n) − 1]` where `n` is the sample count.

> **cold vs warm gap**: Cold timings include JIT interpretation overhead — often 3–10× slower than warm. The warm p99 is the relevant figure for production use.

---

### Memory

Three complementary memory metrics, each measuring a different layer.

#### Process-level private bytes (measured by the PowerShell orchestrator)

`PrivateMemorySize64` is polled every 100 ms while the Java process runs. It counts bytes committed exclusively to this process (not shared pages like the JVM DLL), as reported by the Windows kernel.

| Column | How it is calculated |
|--------|----------------------|
| `peak_private_memory_mb` | Maximum `PrivateMemorySize64` observed during the process lifetime, in MB. Includes JVM overhead (stack, code cache, JIT buffers, `-Xms256m` pre-committed heap). |
| `net_private_mb` | `peak_private_memory_mb` minus the baseline measured on a no-op JVM process (same JVM flags, no library loaded). Isolates the memory attributable to the library itself. |

The no-op baseline is measured once before all strategies and typically runs at ~360 MB, dominated by `-Xms256m`.

#### Java heap delta (measured inside the JVM)

| Column | How it is calculated |
|--------|----------------------|
| `heap_delta_mb` | `(totalMemory − freeMemory)` measured after `initialize()` minus the same value measured before (both after a forced GC triple-call). Captures heap objects allocated by the library. |

#### JOL deep size (measured inside the JVM)

| Column | How it is calculated |
|--------|----------------------|
| `jol_mb` | `GraphLayout.parseInstance(strategy).totalSize()` from [Java Object Layout](https://openjdk.org/projects/code-tools/jol/). Walks the full object graph reachable from the strategy instance and sums the retained heap in bytes. Returns `unavailable` if the strategy stores data in static fields (e.g. LatLongToTimezoneMaven, geotimezone), because static fields are not reachable from the instance graph. |

> **Which memory metric to use**: `net_private_mb` is the most complete (includes off-heap buffers, memory-mapped files); `jol_mb` is the most precise for on-heap object graphs and matches the figures cited in timeshape's own documentation; `heap_delta_mb` is a quick heap-only estimate.

---

### Accuracy

Accuracy is measured on a **separate fixed set of 15 cases** chosen so that every strategy — including the most restrictive (eu-ea, lat 20–72, lon −25–145) — can answer all of them without skipping. This makes `accuracy_pct` comparable across strategies regardless of their region restriction.

The 15 cases are:
- 7 large city centres (easy baseline: Paris, Berlin, Tokyo, Shanghai, Seoul, Delhi, Istanbul)
- 4 hard border points (Pyrenees FR/ES ~2 km apart; Amur River RU/CN ~1 km apart)
- 4 island/enclave cases (Llívia Spanish enclave in France, Canary Islands, Chiasso CH, Como IT)

| Column | How it is calculated |
|--------|----------------------|
| `accuracy_pct` | `accuracy_correct / accuracy_attempted × 100`. Skipped cases (outside region) are excluded from both numerator and denominator. |
| `accuracy_correct` | Number of cases where `actual.equals(expected)` |
| `accuracy_attempted` | Number of cases attempted (not skipped) |

---

### Per-case status columns

The 20 per-case columns record the outcome of each lookup during the **cold pass**. Cases are designed to stress geographic precision: timezone borders, small islands, coastal ambiguity, and open ocean.

#### Status values

| Value | Meaning |
|-------|---------|
| `OK` | Returned value matches expected (or both are null for ocean points) |
| `KO(expected=X actual=Y)` | Wrong timezone returned |
| `NULL(expected=X)` | Library returned null but a specific timezone was expected |
| `TZ_UNEXPECTED(Y)` | Library returned a timezone but null was expected (e.g. ocean point) |
| `SKIP_OUT_OF_REGION` | Coordinate is outside this strategy's bounding box; lookup not attempted |

#### Timezone border cases

Points chosen to be within ~1–2 km of each other across a timezone boundary. A library that uses coarse polygon data or country-level lookup may return the same timezone for both sides.

| Column | Coordinates | Expected |
|--------|-------------|----------|
| `col_du_pourtalet_fr` | 42.865°N, 0.540°W | `Europe/Paris` — French side of Pyrenees pass |
| `col_du_pourtalet_es` | 42.845°N, 0.540°W | `Europe/Madrid` — Spanish side, ~2 km south |
| `blagoveshchensk_ru` | 50.283°N, 127.541°E | `Asia/Yakutsk` — Russian bank of the Amur River |
| `heihe_cn` | 50.244°N, 127.489°E | `Asia/Shanghai` — Chinese bank, ~1 km across the river |
| `indiana_us` | 39.768°N, 86.158°W | `America/Indiana/Indianapolis` — UTC−5 no-DST enclave in an otherwise Central Time state |
| `arizona_us` | 33.448°N, 112.074°W | `America/Phoenix` — UTC−7 no-DST (most of Arizona does not observe DST) |

#### Small islands and enclaves

Isolated or politically anomalous territories where the timezone boundary does not follow a simple country outline.

| Column | Coordinates | Expected |
|--------|-------------|----------|
| `lord_howe_au` | 31.556°S, 159.077°E | `Australia/Lord_Howe` — UTC+10:30/+11, island of ~350 inhabitants |
| `chatham_nz` | 43.950°S, 176.560°W | `Pacific/Chatham` — UTC+12:45/+13:45, unique non-integer offset |
| `reunion_fr` | 21.115°S, 55.536°E | `Indian/Reunion` |
| `canary_es` | 28.124°N, 15.436°W | `Atlantic/Canary` — Spanish territory on the Atlantic |
| `llivia_es` | 42.467°N, 1.985°E | `Europe/Madrid` — Spanish enclave entirely surrounded by French territory |

#### Coastal / ambiguous (null expected)

Points in open water close to coastlines where the correct answer is null (no land timezone applies). Some libraries return the nearest land timezone instead.

| Column | Location |
|--------|----------|
| `english_channel` | Mid-Channel between UK and France |
| `strait_of_malacca` | Open sea between Malaysia and Sumatra |
| `cape_town_offshore` | Just off the South African coast |

#### Open ocean (null expected)

Points well away from any landmass. The correct answer is null. Any non-null return is flagged as `TZ_UNEXPECTED`.

| Column | Location |
|--------|----------|
| `atlantic_equator` | Equatorial Atlantic (0°N, 25°W) |
| `north_pacific` | North Pacific (20°N, 150°W) |
| `indian_ocean` | Indian Ocean (15°S, 70°E) |
| `arctic` | Near North Pole (89°N, 0°E) |
| `southern_ocean` | Southern Ocean (55°S, 60°W) |
| `north_sea` | North Sea between UK and Norway (57°N, 3°E) |

---

## Implementation notes

- Each strategy runs in a **separate JVM process** so that memory measurements are not contaminated across strategies.
- The JVM is launched with `-Xms256m -Xmx2g`. The 256 MB pre-committed heap is subtracted out via the no-op baseline in `net_private_mb`.
- `forceGc()` calls `System.gc()` three times with 150 ms pauses between each to reduce heap measurement noise before taking heap snapshots.
- Timings use `System.nanoTime()` (monotonic clock, not wall clock).
- All floating-point values use `Locale.ROOT` for decimal formatting (`.` as separator).
