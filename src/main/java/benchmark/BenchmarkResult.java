package benchmark;

import java.util.LinkedHashMap;
import java.util.Map;

public class BenchmarkResult {
    private final String strategy;
    private final long initMs;
    private final long cleanupMs;
    private final long heapBeforeBytes;
    private final long heapAfterInitBytes;
    private final long jolSizeBytes;
    private final long heapAfterCleanupBytes;
    private final double lookupTotalMs;
    private final double coldAvgUs;
    private final double warmAvgUs;
    private final double warmP50Us;
    private final double warmP95Us;
    private final double warmP99Us;
    private final int totalCases;
    private final int successCount;
    private final int failureCount;
    private final int nullCount;
    private final int skippedCount;
    private final int accuracyCorrect;
    private final int accuracyAttempted;
    private final double accuracyPct;
    private final LinkedHashMap<String, String> caseStatuses;

    public BenchmarkResult(
            String strategy,
            long initMs,
            long cleanupMs,
            long heapBeforeBytes,
            long heapAfterInitBytes,
            long jolSizeBytes,
            long heapAfterCleanupBytes,
            double lookupTotalMs,
            double coldAvgUs,
            double warmAvgUs,
            double warmP50Us,
            double warmP95Us,
            double warmP99Us,
            int totalCases,
            int successCount,
            int failureCount,
            int nullCount,
            int skippedCount,
            int accuracyCorrect,
            int accuracyAttempted,
            double accuracyPct,
            LinkedHashMap<String, String> caseStatuses) {
        this.strategy = strategy;
        this.initMs = initMs;
        this.cleanupMs = cleanupMs;
        this.heapBeforeBytes = heapBeforeBytes;
        this.heapAfterInitBytes = heapAfterInitBytes;
        this.jolSizeBytes = jolSizeBytes;
        this.heapAfterCleanupBytes = heapAfterCleanupBytes;
        this.lookupTotalMs = lookupTotalMs;
        this.coldAvgUs = coldAvgUs;
        this.warmAvgUs = warmAvgUs;
        this.warmP50Us = warmP50Us;
        this.warmP95Us = warmP95Us;
        this.warmP99Us = warmP99Us;
        this.totalCases = totalCases;
        this.successCount = successCount;
        this.failureCount = failureCount;
        this.nullCount = nullCount;
        this.skippedCount = skippedCount;
        this.accuracyCorrect = accuracyCorrect;
        this.accuracyAttempted = accuracyAttempted;
        this.accuracyPct = accuracyPct;
        this.caseStatuses = caseStatuses;
    }

    public String getStrategy() { return strategy; }
    public long getInitMs() { return initMs; }
    public long getCleanupMs() { return cleanupMs; }
    public long getHeapBeforeBytes() { return heapBeforeBytes; }
    public long getHeapAfterInitBytes() { return heapAfterInitBytes; }
    public long getHeapDeltaBytes() { return heapAfterInitBytes - heapBeforeBytes; }
    public long getHeapAfterCleanupBytes() { return heapAfterCleanupBytes; }
    public double getLookupTotalMs() { return lookupTotalMs; }
    public double getColdAvgUs() { return coldAvgUs; }
    public double getWarmAvgUs() { return warmAvgUs; }
    public double getWarmP50Us() { return warmP50Us; }
    public double getWarmP95Us() { return warmP95Us; }
    public double getWarmP99Us() { return warmP99Us; }
    public int getTotalCases() { return totalCases; }
    public int getSuccessCount() { return successCount; }
    public int getFailureCount() { return failureCount; }
    public int getNullCount() { return nullCount; }
    public int getSkippedCount() { return skippedCount; }
    public int getAccuracyCorrect() { return accuracyCorrect; }
    public int getAccuracyAttempted() { return accuracyAttempted; }
    public double getAccuracyPct() { return accuracyPct; }
    public Map<String, String> getCaseStatuses() { return caseStatuses; }

    public String toJavaResultLine() {
        StringBuilder line = new StringBuilder("JAVA_RESULT");
        append(line, "strategy", strategy);
        append(line, "init_ms", Long.toString(initMs));
        append(line, "cleanup_ms", Long.toString(cleanupMs));
        append(line, "heap_before_mb", MemoryUtils.formatMb(heapBeforeBytes));
        append(line, "heap_after_init_mb", MemoryUtils.formatMb(heapAfterInitBytes));
        append(line, "heap_delta_mb", MemoryUtils.formatMb(getHeapDeltaBytes()));
        append(line, "jol_mb", jolSizeBytes >= 0 ? MemoryUtils.formatMb(jolSizeBytes) : "unavailable");
        append(line, "heap_after_cleanup_mb", MemoryUtils.formatMb(heapAfterCleanupBytes));
        append(line, "lookup_total_ms", String.format(java.util.Locale.ROOT, "%.3f", lookupTotalMs));
        append(line, "cold_avg_us", String.format(java.util.Locale.ROOT, "%.3f", coldAvgUs));
        append(line, "warm_avg_us", String.format(java.util.Locale.ROOT, "%.3f", warmAvgUs));
        append(line, "warm_p50_us", String.format(java.util.Locale.ROOT, "%.3f", warmP50Us));
        append(line, "warm_p95_us", String.format(java.util.Locale.ROOT, "%.3f", warmP95Us));
        append(line, "warm_p99_us", String.format(java.util.Locale.ROOT, "%.3f", warmP99Us));
        append(line, "accuracy_pct", String.format(java.util.Locale.ROOT, "%.1f", accuracyPct));
        append(line, "accuracy_correct", Integer.toString(accuracyCorrect));
        append(line, "accuracy_attempted", Integer.toString(accuracyAttempted));
        append(line, "skipped_count", Integer.toString(skippedCount));
        for (Map.Entry<String, String> entry : caseStatuses.entrySet()) {
            append(line, entry.getKey(), entry.getValue());
        }
        return line.toString();
    }

    private static void append(StringBuilder line, String key, String value) {
        line.append(',').append(key).append('=').append(value == null ? "" : value);
    }
}
