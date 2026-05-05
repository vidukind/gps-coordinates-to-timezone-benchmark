package benchmark;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

public final class CsvWriter {

    /** All 74 per-case column labels in canonical order (must match Main.allCases()). */
    public static final List<String> TEST_COLUMNS = Arrays.asList(
            // SET A — precision_normal / EU centres (A1)
            "paris_center", "milan_center", "rome_center", "berlin_center",
            "warsaw_center", "london_center", "dublin_center", "madrid_center",
            "lisbon_center", "athens_center", "helsinki_center", "moscow_center",
            "zurich_center", "vienna_center", "prague_center", "budapest_center",
            "bucharest_center",
            // SET A — precision_normal / EU borders (A2)
            "como_it_5km_from_ch", "varese_it_15km_from_ch",
            "mendrisio_ch_10km_from_it", "lugano_ch_25km_from_it", "chiasso_ch_border_town",
            "badajoz_es_5km_from_pt", "elvas_pt_10km_from_es",
            "hendaye_fr_border_es", "irun_es_border_fr",
            "lappeenranta_fi_30km_from_ru", "vyborg_ru_30km_from_fi",
            "frankfurt_oder_de_border_pl", "slubice_pl_border_de",
            // SET A — precision_normal / EA centres (A3)
            "tokyo_center", "osaka_center", "sapporo_center",
            "seoul_center", "busan_center",
            "beijing_center", "shanghai_center", "shenzhen_center",
            "hong_kong_center", "macau_center",
            "taipei_center", "kaohsiung_center",
            "ulaanbaatar_center", "vladivostok_center",
            // SET A — precision_normal / EA borders (A4)
            "shenzhen_cn_near_hk", "hong_kong_near_cn",
            "zhuhai_cn_near_macau", "macau_near_cn",
            "erenhot_cn_near_mn", "zamyn_uud_mn_near_cn",
            "suifenhe_cn_near_ru", "pogranichny_ru_near_cn",
            "dandong_cn_near_kp", "sinuiju_kp_near_cn",
            // SET B — edge_capability / maritime NON_NULL (B1)
            "mediterranean_between_fr_it", "adriatic_between_it_hr",
            "english_channel_mid", "north_sea_mid", "baltic_sea_mid",
            "east_china_sea_mid", "sea_of_japan_mid",
            "pacific_east_of_japan", "south_china_sea_mid",
            // SET B — edge_capability / small islands EXACT (B2)
            "jersey_island", "guernsey_island", "isle_of_man",
            "okinawa_jp", "jeju_kr", "kinmen_tw_near_cn",
            // SET B — edge_capability / near-border INFO_ONLY (B3)
            "italy_switzerland_exactish_border", "spain_portugal_exactish_border",
            "france_spain_exactish_border", "china_hongkong_exactish_border",
            "china_mongolia_exactish_border");

    public static final List<String> FINAL_COLUMNS;

    static {
        List<String> columns = new ArrayList<>(Arrays.asList(
                "strategy", "jar_size_mb",
                "init_ms", "cleanup_ms",
                "cold_avg_us", "warm_avg_us", "warm_p50_us", "warm_p95_us", "warm_p99_us",
                "lookup_total_ms",
                "heap_delta_mb", "jol_mb", "peak_private_memory_mb", "net_private_mb",
                "normal_total", "normal_success", "normal_failure", "normal_null",
                "normal_skipped", "normal_accuracy_pct",
                "edge_total", "edge_success", "edge_failure", "edge_skipped", "edge_accuracy_pct",
                "info_only_total", "info_only_non_null", "info_only_null", "info_only_skipped"));
        columns.addAll(TEST_COLUMNS);
        FINAL_COLUMNS = java.util.Collections.unmodifiableList(columns);
    }

    private CsvWriter() {}

    public static String escape(String value) {
        if (value == null) return "";
        boolean needsQuotes = value.indexOf(',') >= 0 || value.indexOf('"') >= 0
                || value.indexOf('\n') >= 0 || value.indexOf('\r') >= 0;
        if (!needsQuotes) return value;
        return "\"" + value.replace("\"", "\"\"") + "\"";
    }
}
