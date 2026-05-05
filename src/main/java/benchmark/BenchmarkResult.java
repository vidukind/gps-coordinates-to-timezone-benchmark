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
    // SET A — precision_normal (EXACT mode)
    private final int normalTotal;
    private final int normalSuccess;
    private final int normalFailure;
    private final int normalNull;
    private final int normalSkipped;
    private final double normalAccuracyPct;
    // SET B — edge_capability (EXACT + NON_NULL modes)
    private final int edgeTotal;
    private final int edgeSuccess;
    private final int edgeFailure;
    private final int edgeSkipped;
    private final double edgeAccuracyPct;
    // SET B — info_only (INFO_ONLY mode, not scored)
    private final int infoOnlyTotal;
    private final int infoOnlyNonNull;
    private final int infoOnlyNull;
    private final int infoOnlySkipped;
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
            int normalTotal, int normalSuccess, int normalFailure, int normalNull, int normalSkipped,
            double normalAccuracyPct,
            int edgeTotal, int edgeSuccess, int edgeFailure, int edgeSkipped,
            double edgeAccuracyPct,
            int infoOnlyTotal, int infoOnlyNonNull, int infoOnlyNull, int infoOnlySkipped,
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
        this.normalTotal = normalTotal;
        this.normalSuccess = normalSuccess;
        this.normalFailure = normalFailure;
        this.normalNull = normalNull;
        this.normalSkipped = normalSkipped;
        this.normalAccuracyPct = normalAccuracyPct;
        this.edgeTotal = edgeTotal;
        this.edgeSuccess = edgeSuccess;
        this.edgeFailure = edgeFailure;
        this.edgeSkipped = edgeSkipped;
        this.edgeAccuracyPct = edgeAccuracyPct;
        this.infoOnlyTotal = infoOnlyTotal;
        this.infoOnlyNonNull = infoOnlyNonNull;
        this.infoOnlyNull = infoOnlyNull;
        this.infoOnlySkipped = infoOnlySkipped;
        this.caseStatuses = caseStatuses;
    }

    public long getHeapDeltaBytes() { return heapAfterInitBytes - heapBeforeBytes; }
    public Map<String, String> getCaseStatuses() { return caseStatuses; }

    public String toJavaResultLine() {
        StringBuilder line = new StringBuilder("JAVA_RESULT");
        append(line, "strategy",           strategy);
        append(line, "init_ms",            Long.toString(initMs));
        append(line, "cleanup_ms",         Long.toString(cleanupMs));
        append(line, "heap_before_mb",     MemoryUtils.formatMb(heapBeforeBytes));
        append(line, "heap_after_init_mb", MemoryUtils.formatMb(heapAfterInitBytes));
        append(line, "heap_delta_mb",      MemoryUtils.formatMb(getHeapDeltaBytes()));
        append(line, "jol_mb",             jolSizeBytes >= 0 ? MemoryUtils.formatMb(jolSizeBytes) : "unavailable");
        append(line, "heap_after_cleanup_mb", MemoryUtils.formatMb(heapAfterCleanupBytes));
        append(line, "lookup_total_ms",    fmt3(lookupTotalMs));
        append(line, "cold_avg_us",        fmt3(coldAvgUs));
        append(line, "warm_avg_us",        fmt3(warmAvgUs));
        append(line, "warm_p50_us",        fmt3(warmP50Us));
        append(line, "warm_p95_us",        fmt3(warmP95Us));
        append(line, "warm_p99_us",        fmt3(warmP99Us));
        append(line, "normal_total",       Integer.toString(normalTotal));
        append(line, "normal_success",     Integer.toString(normalSuccess));
        append(line, "normal_failure",     Integer.toString(normalFailure));
        append(line, "normal_null",        Integer.toString(normalNull));
        append(line, "normal_skipped",     Integer.toString(normalSkipped));
        append(line, "normal_accuracy_pct", fmt1(normalAccuracyPct));
        append(line, "edge_total",         Integer.toString(edgeTotal));
        append(line, "edge_success",       Integer.toString(edgeSuccess));
        append(line, "edge_failure",       Integer.toString(edgeFailure));
        append(line, "edge_skipped",       Integer.toString(edgeSkipped));
        append(line, "edge_accuracy_pct",  fmt1(edgeAccuracyPct));
        append(line, "info_only_total",    Integer.toString(infoOnlyTotal));
        append(line, "info_only_non_null", Integer.toString(infoOnlyNonNull));
        append(line, "info_only_null",     Integer.toString(infoOnlyNull));
        append(line, "info_only_skipped",  Integer.toString(infoOnlySkipped));
        for (Map.Entry<String, String> entry : caseStatuses.entrySet()) {
            append(line, entry.getKey(), entry.getValue());
        }
        return line.toString();
    }

    private static String fmt3(double v) { return String.format(java.util.Locale.ROOT, "%.3f", v); }
    private static String fmt1(double v) { return String.format(java.util.Locale.ROOT, "%.1f", v); }

    private static void append(StringBuilder line, String key, String value) {
        line.append(',').append(key).append('=').append(value == null ? "" : value);
    }
}
