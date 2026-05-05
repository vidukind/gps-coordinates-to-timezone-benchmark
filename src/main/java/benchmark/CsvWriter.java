package benchmark;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

public final class CsvWriter {
    public static final List<String> TEST_COLUMNS = Arrays.asList(
            // Timezone borders
            "col_du_pourtalet_fr", "col_du_pourtalet_es",
            "blagoveshchensk_ru",  "heihe_cn",
            "indiana_us",          "arizona_us",
            // Small islands & enclaves
            "lord_howe_au", "chatham_nz", "reunion_fr", "canary_es", "llivia_es",
            // Coastal ambiguous (null expected)
            "english_channel", "strait_of_malacca", "cape_town_offshore",
            // Open ocean (null expected)
            "atlantic_equator", "north_pacific", "indian_ocean",
            "arctic", "southern_ocean", "north_sea");

    public static final List<String> FINAL_COLUMNS;

    static {
        List<String> columns = new ArrayList<>(Arrays.asList(
                "strategy",
                "jar_size_mb",
                "init_ms",
                "cleanup_ms",
                "cold_avg_us",
                "warm_avg_us",
                "warm_p50_us",
                "warm_p95_us",
                "warm_p99_us",
                "lookup_total_ms",
                "heap_before_mb",
                "heap_after_init_mb",
                "heap_delta_mb",
                "jol_mb",
                "peak_private_memory_mb",
                "net_private_mb",
                "accuracy_pct",
                "accuracy_correct",
                "accuracy_attempted",
                "skipped_count"));
        columns.addAll(TEST_COLUMNS);
        FINAL_COLUMNS = java.util.Collections.unmodifiableList(columns);
    }

    private CsvWriter() {
    }

    public static String escape(String value) {
        if (value == null) {
            return "";
        }
        boolean needsQuotes = value.indexOf(',') >= 0 || value.indexOf('"') >= 0
                || value.indexOf('\n') >= 0 || value.indexOf('\r') >= 0;
        if (!needsQuotes) {
            return value;
        }
        return "\"" + value.replace("\"", "\"\"") + "\"";
    }
}
