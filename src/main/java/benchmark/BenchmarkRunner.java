package benchmark;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;

public class BenchmarkRunner {
    private static final int WARMUP_ROUNDS = 50;
    private static final int MEASURE_ROUNDS = 100;

    private final List<TimezoneTestCase> edgeCases;
    private final List<TimezoneTestCase> accuracyCases;

    public BenchmarkRunner(List<TimezoneTestCase> edgeCases, List<TimezoneTestCase> accuracyCases) {
        this.edgeCases = edgeCases;
        this.accuracyCases = accuracyCases;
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

        // Phase 1 — Cold: single pass, record statuses and cold timing
        LinkedHashMap<String, String> statuses = new LinkedHashMap<>();
        int successCount = 0;
        int failureCount = 0;
        int nullCount = 0;
        int skippedCount = 0;
        int coldAttempted = 0;

        long coldStart = System.nanoTime();
        for (TimezoneTestCase tc : edgeCases) {
            if (!strategy.supports(tc.getLatitude(), tc.getLongitude())) {
                skippedCount++;
                statuses.put(tc.getLabel(), "SKIP_OUT_OF_REGION");
                continue;
            }
            coldAttempted++;
            String actual = strategy.lookup(tc.getLatitude(), tc.getLongitude());
            String expected = tc.getExpectedTimezone();
            String status;
            if (actual == null && expected == null) {
                successCount++;
                status = "OK";
            } else if (actual == null) {
                nullCount++;
                status = "NULL(expected=" + expected + ")";
            } else if (expected == null) {
                failureCount++;
                status = "TZ_UNEXPECTED(" + actual + ")";
            } else if (actual.equals(expected)) {
                successCount++;
                status = "OK";
            } else {
                failureCount++;
                status = "KO(expected=" + expected + " actual=" + actual + ")";
            }
            statuses.put(tc.getLabel(), status);
        }
        long coldNanos = System.nanoTime() - coldStart;
        double lookupTotalMs = coldNanos / 1_000_000.0;
        double coldAvgUs = coldAttempted == 0 ? 0.0 : coldNanos / 1_000.0 / coldAttempted;

        // Phase 2 — Warm-up (JIT compilation, results discarded)
        for (int r = 0; r < WARMUP_ROUNDS; r++) {
            for (TimezoneTestCase tc : edgeCases) {
                if (strategy.supports(tc.getLatitude(), tc.getLongitude())) {
                    strategy.lookup(tc.getLatitude(), tc.getLongitude());
                }
            }
        }

        // Phase 3 — Warm measure: collect individual lookup timings
        List<Long> warmTimings = new ArrayList<>();
        for (int r = 0; r < MEASURE_ROUNDS; r++) {
            for (TimezoneTestCase tc : edgeCases) {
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

        // Phase 4 — Accuracy: fixed set comparable across all strategies
        int accuracyCorrect = 0;
        int accuracyAttempted = 0;
        for (TimezoneTestCase tc : accuracyCases) {
            if (!strategy.supports(tc.getLatitude(), tc.getLongitude())) {
                continue;
            }
            accuracyAttempted++;
            String actual = strategy.lookup(tc.getLatitude(), tc.getLongitude());
            if (actual != null && actual.equals(tc.getExpectedTimezone())) {
                accuracyCorrect++;
            }
        }
        double accuracyPct = accuracyAttempted == 0 ? 0.0
                : accuracyCorrect * 100.0 / accuracyAttempted;

        // Cleanup
        long cleanupStart = System.nanoTime();
        strategy.cleanup();
        long cleanupMs = nanosToMillis(System.nanoTime() - cleanupStart);

        MemoryUtils.forceGc();
        long heapAfterCleanup = MemoryUtils.usedHeapBytes();

        return new BenchmarkResult(
                strategy.name(),
                initMs,
                cleanupMs,
                heapBefore,
                heapAfterInit,
                jolSizeBytes,
                heapAfterCleanup,
                lookupTotalMs,
                coldAvgUs,
                warmAvgUs,
                warmP50Us,
                warmP95Us,
                warmP99Us,
                edgeCases.size(),
                successCount,
                failureCount,
                nullCount,
                skippedCount,
                accuracyCorrect,
                accuracyAttempted,
                accuracyPct,
                statuses);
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
