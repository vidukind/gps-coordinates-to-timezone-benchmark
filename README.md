# GPS-to-Timezone Benchmark

Benchmarks Java libraries that resolve a (latitude, longitude) coordinate to an IANA timezone identifier. Measures startup time, per-lookup latency (cold and warm), heap usage, and geographic accuracy across 74 test cases split into two sets: SET A (54 land-based EU and East Asia locations, primary precision metric) and SET B (15 scored sea/island cases plus 5 unscored near-border cases).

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
| `timeshape-eurasia` | timeshape | lat -10...72, lon -25...180 |
| `timeshape-eu-ea` | timeshape | lat 20...72, lon -25...145 |
| `timezonemap-world` | timezonemap | whole globe |
| `timezonemap-eurasia` | timezonemap | lat -10...72, lon -25...180 |
| `latlongtotimezone-world` | LatLongToTimezoneMaven | whole globe |
| `geotimezone-world` | geotimezone | whole globe |

> `timezonemap-eu-ea` is omitted: `TimeZoneMap.forRegion()` exhibits a pathological multi-hour initialisation for that bounding box.

## How to run

```powershell
.\run-benchmark.ps1
```

Prerequisites: JDK 11 and Maven under `.tools\` (installed by `.\bootstrap-tools.ps1`), or system-wide `java`/`mvn` on `PATH`.

The script compiles the project, downloads versioned JARs into `target\versioned\`, runs each strategy in a separate JVM process, and writes `benchmark-results.csv` plus HTML reports for each language.

Optional parameters:

| Parameter | Default | Description |
|-----------|---------|-------------|
| `-PollMilliseconds N` | 100 | Memory sampling interval (ms) |
| `-BenchmarkCpuCount N` | 2 | CPUs assigned to each benchmark JVM |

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

Two measurement phases run on the same 74 test cases used for per-case status columns.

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

Percentile formula: `sorted[ceil(p/100 × n) - 1]` where `n` is the sample count.

> **cold vs warm gap**: Cold timings include JIT interpretation overhead, often 3-10x slower than warm. The warm p99 is the relevant figure for production use.

---

### Memory

Three complementary memory metrics, each measuring a different layer.

#### Process-level private bytes (measured by the PowerShell orchestrator)

`PrivateMemorySize64` is polled every 100 ms (configurable) while the Java process runs. It counts bytes committed exclusively to this process (not shared pages like the JVM DLL), as reported by the Windows kernel.

| Column | How it is calculated |
|--------|----------------------|
| `peak_private_memory_mb` | Maximum `PrivateMemorySize64` observed during the process lifetime, in MB. Includes JVM overhead (stack, code cache, JIT buffers, `-Xms256m` pre-committed heap). |
| `net_private_mb` | `peak_private_memory_mb` minus the baseline measured on a no-op JVM process (same JVM flags, no library loaded). Isolates the memory attributable to the library itself. |

The no-op baseline is measured once before all strategies and typically runs at ~340 MB, dominated by `-Xms256m`.

#### Java heap delta (measured inside the JVM)

| Column | How it is calculated |
|--------|----------------------|
| `heap_delta_mb` | `(totalMemory - freeMemory)` measured after `initialize()` minus the same value measured before (both after a forced GC triple-call). Captures heap objects allocated by the library. |

#### JOL deep size (measured inside the JVM)

| Column | How it is calculated |
|--------|----------------------|
| `jol_mb` | `GraphLayout.parseInstance(strategy).totalSize()` from [Java Object Layout](https://openjdk.org/projects/code-tools/jol/). Walks the full object graph reachable from the strategy instance and sums the retained heap in bytes. Returns `unavailable` if the strategy stores data in static fields (e.g. LatLongToTimezoneMaven, geotimezone), because static fields are not reachable from the instance graph. |

> **Which memory metric to use**: `net_private_mb` is the most complete (includes off-heap buffers, memory-mapped files); `jol_mb` is the most precise for on-heap object graphs and matches the figures cited in timeshape's own documentation; `heap_delta_mb` is a quick heap-only estimate.

---

### Geographic accuracy

Accuracy is measured across 74 test cases divided into two independent sets. The sets have different goals, different scoring modes, and produce separate metrics.

#### SET A — precision_normal (primary metric)

54 land-based cases across Europe and East Asia, all within the bounding box of every strategy including the most restrictive (`timeshape-eu-ea`, lat 20-72, lon -25 to 145). Because no strategy skips any SET A case, `normal_accuracy_pct` is directly comparable across all strategies.

Mode: **EXACT** — the returned IANA timezone identifier must equal the expected value exactly.

The 54 cases are organized in four sub-groups:

**A1 — EU city centres (17)**

Baseline correctness check for the most common European timezones.

| Case | Coordinates | Expected |
|------|-------------|----------|
| `paris_center` | 48.86°N, 2.35°E | `Europe/Paris` |
| `milan_center` | 45.46°N, 9.19°E | `Europe/Rome` |
| `rome_center` | 41.90°N, 12.50°E | `Europe/Rome` |
| `berlin_center` | 52.52°N, 13.41°E | `Europe/Berlin` |
| `warsaw_center` | 52.23°N, 21.01°E | `Europe/Warsaw` |
| `london_center` | 51.51°N, 0.13°W | `Europe/London` |
| `dublin_center` | 53.35°N, 6.26°W | `Europe/Dublin` |
| `madrid_center` | 40.42°N, 3.70°W | `Europe/Madrid` |
| `lisbon_center` | 38.72°N, 9.14°W | `Europe/Lisbon` |
| `athens_center` | 37.98°N, 23.73°E | `Europe/Athens` |
| `helsinki_center` | 60.17°N, 24.94°E | `Europe/Helsinki` |
| `moscow_center` | 55.76°N, 37.62°E | `Europe/Moscow` |
| `zurich_center` | 47.38°N, 8.54°E | `Europe/Zurich` |
| `vienna_center` | 48.21°N, 16.37°E | `Europe/Vienna` |
| `prague_center` | 50.08°N, 14.44°E | `Europe/Prague` |
| `budapest_center` | 47.50°N, 19.04°E | `Europe/Budapest` |
| `bucharest_center` | 44.43°N, 26.10°E | `Europe/Bucharest` |

**A2 — EU timezone borders (13)**

Pairs of towns a few km apart across a timezone boundary. Coarse polygon data or country-level lookup commonly fails here.

| Case | Coordinates | Expected | Notes |
|------|-------------|----------|-------|
| `como_it_5km_from_ch` | 45.81°N, 9.09°E | `Europe/Rome` | Italy, ~5 km south of Switzerland |
| `varese_it_15km_from_ch` | 45.82°N, 8.83°E | `Europe/Rome` | Italy, ~15 km from Switzerland |
| `mendrisio_ch_10km_from_it` | 45.87°N, 8.98°E | `Europe/Zurich` | Switzerland, ~10 km from Italy (mirror of Como) |
| `lugano_ch_25km_from_it` | 46.00°N, 8.95°E | `Europe/Zurich` | Italian-speaking Switzerland, 25 km from border |
| `chiasso_ch_border_town` | 45.83°N, 9.03°E | `Europe/Zurich` | Swiss town almost on the Italian border |
| `badajoz_es_5km_from_pt` | 38.88°N, 6.97°W | `Europe/Madrid` | Spain, ~5 km from Portugal |
| `elvas_pt_10km_from_es` | 38.88°N, 7.16°W | `Europe/Lisbon` | Portugal, ~10 km from Spain (mirror of Badajoz) |
| `hendaye_fr_border_es` | 43.36°N, 1.77°W | `Europe/Paris` | France on the Atlantic coast at the Spanish border |
| `irun_es_border_fr` | 43.34°N, 1.79°W | `Europe/Madrid` | Spain, ~3 km from Hendaye (mirror) |
| `lappeenranta_fi_30km_from_ru` | 61.06°N, 28.19°E | `Europe/Helsinki` | Finland, ~30 km from Russia |
| `vyborg_ru_30km_from_fi` | 60.71°N, 28.75°E | `Europe/Moscow` | Russia, ~30 km from Finland (mirror) |
| `frankfurt_oder_de_border_pl` | 52.35°N, 14.55°E | `Europe/Berlin` | Germany on Polish border; same UTC+1 as Poland but different TZID |
| `slubice_pl_border_de` | 52.35°N, 14.56°E | `Europe/Warsaw` | Poland across the Oder river from Frankfurt (Oder) |

**A3 — East Asia city centres (14)**

Primary East Asia coverage baseline.

| Case | Coordinates | Expected |
|------|-------------|----------|
| `tokyo_center` | 35.68°N, 139.65°E | `Asia/Tokyo` |
| `osaka_center` | 34.69°N, 135.50°E | `Asia/Tokyo` |
| `sapporo_center` | 43.06°N, 141.35°E | `Asia/Tokyo` |
| `seoul_center` | 37.57°N, 126.98°E | `Asia/Seoul` |
| `busan_center` | 35.18°N, 129.08°E | `Asia/Seoul` |
| `beijing_center` | 39.90°N, 116.41°E | `Asia/Shanghai` |
| `shanghai_center` | 31.23°N, 121.47°E | `Asia/Shanghai` |
| `shenzhen_center` | 22.54°N, 114.06°E | `Asia/Shanghai` |
| `hong_kong_center` | 22.32°N, 114.17°E | `Asia/Hong_Kong` |
| `macau_center` | 22.20°N, 113.54°E | `Asia/Macau` |
| `taipei_center` | 25.03°N, 121.57°E | `Asia/Taipei` |
| `kaohsiung_center` | 22.63°N, 120.30°E | `Asia/Taipei` |
| `ulaanbaatar_center` | 47.89°N, 106.91°E | `Asia/Ulaanbaatar` |
| `vladivostok_center` | 43.12°N, 131.89°E | `Asia/Vladivostok` |

**A4 — East Asia timezone borders (10)**

Border pairs in East Asia where coarse polygon data commonly bleeds across the boundary.

| Case | Coordinates | Expected | Notes |
|------|-------------|----------|-------|
| `shenzhen_cn_near_hk` | 22.54°N, 114.06°E | `Asia/Shanghai` | Mainland China side of CN/HK boundary |
| `hong_kong_near_cn` | 22.32°N, 114.17°E | `Asia/Hong_Kong` | HK side (mirror of Shenzhen) |
| `zhuhai_cn_near_macau` | 22.27°N, 113.58°E | `Asia/Shanghai` | Mainland China adjacent to Macau |
| `macau_near_cn` | 22.20°N, 113.54°E | `Asia/Macau` | Mirror of Zhuhai |
| `erenhot_cn_near_mn` | 43.65°N, 111.98°E | `Asia/Shanghai` | China close to Mongolia |
| `zamyn_uud_mn_near_cn` | 43.72°N, 111.90°E | `Asia/Ulaanbaatar` | Mongolia across the border from Erenhot |
| `suifenhe_cn_near_ru` | 44.42°N, 131.15°E | `Asia/Shanghai` | China close to Russian Far East |
| `pogranichny_ru_near_cn` | 44.41°N, 131.38°E | `Asia/Vladivostok` | Russia close to China (mirror of Suifenhe) |
| `dandong_cn_near_kp` | 40.12°N, 124.40°E | `Asia/Shanghai` | China on the Yalu River opposite North Korea |
| `sinuiju_kp_near_cn` | 40.10°N, 124.40°E | `Asia/Pyongyang` | North Korea across the Yalu from Dandong |

**Scoring columns**

| Column | Description |
|--------|-------------|
| `normal_total` | SET A cases attempted (non-skipped). Always 54 for current strategies. |
| `normal_success` | Cases where `actual.equals(expected)` |
| `normal_failure` | Cases where a timezone was returned but it was wrong |
| `normal_null` | Cases where the library returned null (gap in polygon data) |
| `normal_skipped` | Cases skipped (outside bounding box). Always 0 for current strategies. |
| `normal_accuracy_pct` | `normal_success / normal_total × 100` — primary accuracy metric |

---

#### SET B — edge_capability (secondary metric)

20 scored cases and 5 unscored near-border probes testing behavior beyond normal land coverage.

**B1 — Maritime, mode NON_NULL (9 cases)**

Sea points where the expected behavior is to return *any* timezone rather than null. A GPS tracking service needs a nearest-land timezone for sea coordinates; returning null is a failure.

Pass criterion: `actual != null`

| Case | Coordinates | Notes |
|------|-------------|-------|
| `mediterranean_between_fr_it` | 42.8°N, 7.8°E | Between France, Italy, and Corsica |
| `adriatic_between_it_hr` | 43.2°N, 14.0°E | Between Italy and Croatia |
| `english_channel_mid` | 50.2°N, 1.5°W | Between France and the UK |
| `north_sea_mid` | 56.0°N, 3.0°E | Between UK, Norway, and Denmark |
| `baltic_sea_mid` | 58.0°N, 20.0°E | Surrounded by multiple European zones |
| `east_china_sea_mid` | 30.0°N, 126.0°E | Between China, Japan, and Korea |
| `sea_of_japan_mid` | 39.0°N, 135.0°E | Between Japan, Korea, and Russia |
| `pacific_east_of_japan` | 35.0°N, 150.0°E | Outside eu-ea bounds (lon 150 > 145); `SKIP_OUT_OF_REGION` for `timeshape-eu-ea` |
| `south_china_sea_mid` | 15.0°N, 115.0°E | Outside eu-ea bounds (lat 15 < 20); `SKIP_OUT_OF_REGION` for `timeshape-eu-ea` |

**B2 — Small islands, mode EXACT (6 cases)**

The library must resolve the specific island IANA TZID, not just the nearest continent.

| Case | Coordinates | Expected | Notes |
|------|-------------|----------|-------|
| `jersey_island` | 49.21°N, 2.13°W | `Europe/Jersey` | British Crown dependency; many libraries return `Europe/London` |
| `guernsey_island` | 49.45°N, 2.58°W | `Europe/Guernsey` | British Crown dependency |
| `isle_of_man` | 54.24°N, 4.55°W | `Europe/Isle_of_Man` | British Crown dependency |
| `okinawa_jp` | 26.21°N, 127.68°E | `Asia/Tokyo` | Japanese island far from the main archipelago |
| `jeju_kr` | 33.50°N, 126.53°E | `Asia/Seoul` | South Korean island |
| `kinmen_tw_near_cn` | 24.43°N, 118.32°E | `Asia/Taipei` | Taiwanese island ~5 km from mainland China; coarse data may return `Asia/Shanghai` |

**B3 — Near-border, mode INFO_ONLY (5 cases, not scored)**

Points placed on or very close to a polygon boundary where simplified data can legitimately place them on either side. These are logged in the CSV but never counted in any score.

| Case | Coordinates | Near boundary |
|------|-------------|---------------|
| `italy_switzerland_exactish_border` | 45.84°N, 9.03°E | IT/CH |
| `spain_portugal_exactish_border` | 38.88°N, 7.03°W | ES/PT |
| `france_spain_exactish_border` | 43.34°N, 1.78°W | FR/ES |
| `china_hongkong_exactish_border` | 22.53°N, 114.11°E | CN/HK |
| `china_mongolia_exactish_border` | 43.68°N, 111.95°E | CN/MN |

**Scoring columns**

| Column | Description |
|--------|-------------|
| `edge_total` | SET B EXACT+NON_NULL cases attempted (excludes INFO_ONLY and skipped) |
| `edge_success` | EXACT correct + NON_NULL non-null |
| `edge_failure` | EXACT wrong/null + NON_NULL null |
| `edge_skipped` | Outside bounding box. `timeshape-eu-ea` skips 2 maritime cases. |
| `edge_accuracy_pct` | `edge_success / edge_total × 100` — secondary metric |
| `info_only_total` | INFO_ONLY cases attempted |
| `info_only_non_null` | INFO_ONLY cases returning a timezone (logged only) |
| `info_only_null` | INFO_ONLY cases returning null (logged only) |
| `info_only_skipped` | INFO_ONLY cases outside bounding box |

---

### Per-case status columns

74 per-case columns record the outcome of each lookup during the cold pass. The column name is the case label (e.g. `paris_center`, `jersey_island`).

#### Status values

| Value | Meaning |
|-------|---------|
| `OK` | EXACT mode: returned value matches expected timezone |
| `KO(expected=X actual=Y)` | EXACT mode: wrong timezone returned |
| `NULL(expected=X)` | EXACT mode: library returned null where a specific timezone was expected |
| `NON_NULL(actual=Y)` | NON_NULL mode: pass — library returned a timezone (any value accepted for sea points) |
| `NULL` | NON_NULL mode: fail — library returned null |
| `INFO(actual=Y)` | INFO_ONLY mode: result logged but not scored |
| `INFO(null)` | INFO_ONLY mode: null logged but not scored |
| `SKIP_OUT_OF_REGION` | Coordinate is outside this strategy's bounding box; lookup not attempted |

---

## Implementation notes

- Each strategy runs in a **separate JVM process** so that memory measurements are not contaminated across strategies.
- The JVM is launched with `-Xms256m -Xmx2g`. The 256 MB pre-committed heap is subtracted out via the no-op baseline in `net_private_mb`.
- The JVM is also passed `-XX:ActiveProcessorCount=N` (default 2) to simulate Kubernetes pod CPU limits. JDK 11+ is cgroup-aware and would otherwise see the full host CPU count, which affects GC thread counts and ForkJoinPool parallelism. Pass `-BenchmarkCpuCount N` to `run-benchmark.ps1` to change N.
- On Windows, process affinity is pinned to CPUs 1..N (skipping CPU 0, which handles hardware IRQs) and the process priority is set to `AboveNormal` to reduce scheduler interference.
- `forceGc()` calls `System.gc()` three times with 150 ms pauses between each to reduce heap measurement noise before taking heap snapshots.
- Timings use `System.nanoTime()` (monotonic clock, not wall clock).
- All floating-point values use `Locale.ROOT` for decimal formatting (`.` as separator).
