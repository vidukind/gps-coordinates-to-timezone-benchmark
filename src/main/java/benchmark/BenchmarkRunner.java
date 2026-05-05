package benchmark;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;

public class BenchmarkRunner {
    private static final int WARMUP_ROUNDS  = 50;
    private static final int MEASURE_ROUNDS = 100;

    private final List<TimezoneTestCase> allCases;

    public BenchmarkRunner(List<TimezoneTestCase> allCases) {
        this.allCases = allCases;
    }

    public BenchmarkResult run(TimezoneLookupStrategy strategy) {
        MemoryUtils.forceGc();
        long heapBefore = MemoryUtils.usedHeapBytes();

        long initStart = System.nanoTime();
        strategy.initialize();
        long initMs = nanosToMillis(System.nanoTime() - initStart);

        MemoryUtils.forceGc();
        long heapAfterInit = MemoryUtils.usedHeapBytes();
        long jolSizeBytes = JolUtils.deepSize(strategy);

        // Phase 1 — Cold: single pass, record per-case statuses and cold timing
        LinkedHashMap<String, String> statuses = new LinkedHashMap<>();
        int coldAttempted = 0;

        long coldStart = System.nanoTime();
        for (TimezoneTestCase tc : allCases) {
            if (!strategy.supports(tc.getLatitude(), tc.getLongitude())) {
                statuses.put(tc.getLabel(), "SKIP_OUT_OF_REGION");
                continue;
            }
            coldAttempted++;
            String actual = strategy.lookup(tc.getLatitude(), tc.getLongitude());
            statuses.put(tc.getLabel(), buildStatus(tc, actual));
        }
        long coldNanos = System.nanoTime() - coldStart;
        double lookupTotalMs = coldNanos / 1_000_000.0;
        double coldAvgUs = coldAttempted == 0 ? 0.0 : coldNanos / 1_000.0 / coldAttempted;

        // Phase 2 — Warm-up (JIT compilation, results discarded)
        for (int r = 0; r < WARMUP_ROUNDS; r++) {
            for (TimezoneTestCase tc : allCases) {
                if (strategy.supports(tc.getLatitude(), tc.getLongitude())) {
                    strategy.lookup(tc.getLatitude(), tc.getLongitude());
                }
            }
        }

        // Phase 3 — Warm measure: collect individual lookup timings
        List<Long> warmTimings = new ArrayList<>();
        for (int r = 0; r < MEASURE_ROUNDS; r++) {
            for (TimezoneTestCase tc : allCases) {
                if (strategy.supports(tc.getLatitude(), tc.getLongitude())) {
                    long t0 = System.nanoTime();
                    strategy.lookup(tc.getLatitude(), tc.getLongitude());
                    warmTimings.add(System.nanoTime() - t0);
                }
            }
        }
        long[] sortedWarm = warmTimings.stream().mapToLong(Long::longValue).sorted().toArray();
        double warmAvgUs = sortedWarm.length == 0 ? 0.0
                : Arrays.stream(sortedWarm).average().orElse(0.0) / 1_000.0;
        double warmP50Us = percentileUs(sortedWarm, 50.0);
        double warmP95Us = percentileUs(sortedWarm, 95.0);
        double warmP99Us = percentileUs(sortedWarm, 99.0);

        // Score computation from statuses
        int normalSuccess = 0, normalFailure = 0, normalNull = 0, normalSkipped = 0;
        int edgeSuccess   = 0, edgeFailure   = 0, edgeSkipped   = 0;
        int infoOnlyNonNull = 0, infoOnlyNull = 0, infoOnlySkipped = 0;

        for (TimezoneTestCase tc : allCases) {
            String status = statuses.get(tc.getLabel());
            if (tc.getGroup() == TimezoneTestCase.TestGroup.PRECISION_NORMAL) {
                if ("SKIP_OUT_OF_REGION".equals(status)) normalSkipped++;
                else if ("OK".equals(status))            normalSuccess++;
                else if (status != null && status.startsWith("NULL(")) normalNull++;
                else                                     normalFailure++;
            } else {
                TimezoneTestCase.ExpectedMode mode = tc.getExpectedMode();
                if (mode == TimezoneTestCase.ExpectedMode.INFO_ONLY) {
                    if ("SKIP_OUT_OF_REGION".equals(status))    infoOnlySkipped++;
                    else if ("INFO(null)".equals(status))        infoOnlyNull++;
                    else                                         infoOnlyNonNull++;
                } else {
                    if ("SKIP_OUT_OF_REGION".equals(status))    edgeSkipped++;
                    else if ("OK".equals(status)
                            || (status != null && status.startsWith("NON_NULL("))) edgeSuccess++;
                    else                                         edgeFailure++;
                }
            }
        }

        int normalTotal    = normalSuccess + normalFailure + normalNull;
        int edgeTotal      = edgeSuccess + edgeFailure;
        int infoOnlyTotal  = infoOnlyNonNull + infoOnlyNull;
        double normalAccuracyPct = normalTotal == 0 ? 0.0 : normalSuccess * 100.0 / normalTotal;
        double edgeAccuracyPct   = edgeTotal   == 0 ? 0.0 : edgeSuccess   * 100.0 / edgeTotal;

        // Cleanup
        long cleanupStart = System.nanoTime();
        strategy.cleanup();
        long cleanupMs = nanosToMillis(System.nanoTime() - cleanupStart);

        MemoryUtils.forceGc();
        long heapAfterCleanup = MemoryUtils.usedHeapBytes();

        return new BenchmarkResult(
                strategy.name(),
                initMs, cleanupMs,
                heapBefore, heapAfterInit, jolSizeBytes, heapAfterCleanup,
                lookupTotalMs, coldAvgUs,
                warmAvgUs, warmP50Us, warmP95Us, warmP99Us,
                normalTotal, normalSuccess, normalFailure, normalNull, normalSkipped, normalAccuracyPct,
                edgeTotal, edgeSuccess, edgeFailure, edgeSkipped, edgeAccuracyPct,
                infoOnlyTotal, infoOnlyNonNull, infoOnlyNull, infoOnlySkipped,
                statuses);
    }

    private static String buildStatus(TimezoneTestCase tc, String actual) {
        switch (tc.getExpectedMode()) {
            case EXACT: {
                String expected = tc.getExpectedTimezone();
                if (actual == null) return "NULL(expected=" + expected + ")";
                if (actual.equals(expected)) return "OK";
                return "KO(expected=" + expected + " actual=" + actual + ")";
            }
            case NON_NULL:
                return actual == null ? "NULL" : "NON_NULL(actual=" + actual + ")";
            case INFO_ONLY:
            default:
                return actual == null ? "INFO(null)" : "INFO(actual=" + actual + ")";
        }
    }

    private static double percentileUs(long[] sorted, double pct) {
        if (sorted.length == 0) return 0.0;
        int idx = (int) Math.ceil(pct / 100.0 * sorted.length) - 1;
        return sorted[Math.max(0, Math.min(idx, sorted.length - 1))] / 1_000.0;
    }

    private static long nanosToMillis(long nanos) {
        return Math.round(nanos / 1_000_000.0);
    }
}
