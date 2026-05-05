package benchmark;

public final class MemoryUtils {
    private static final double BYTES_PER_MB = 1024.0 * 1024.0;

    private MemoryUtils() {
    }

    public static void forceGc() {
        for (int i = 0; i < 3; i++) {
            System.gc();
            try {
                Thread.sleep(150);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                return;
            }
        }
    }

    public static long usedHeapBytes() {
        Runtime runtime = Runtime.getRuntime();
        return runtime.totalMemory() - runtime.freeMemory();
    }

    public static double bytesToMb(long bytes) {
        return bytes / BYTES_PER_MB;
    }

    public static String formatMb(long bytes) {
        return String.format(java.util.Locale.ROOT, "%.3f", bytesToMb(bytes));
    }
}
