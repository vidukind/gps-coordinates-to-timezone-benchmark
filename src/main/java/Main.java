import benchmark.BenchmarkResult;
import benchmark.BenchmarkRunner;
import benchmark.CsvWriter;
import benchmark.TimezoneTestCase;
import benchmark.TimezoneTestCase.TestGroup;
import benchmark.TimezoneLookupStrategy;
import benchmark.RegionBounds;
import strategies.GeoTimezoneStrategy;
import strategies.LatLongToTimezoneStrategy;
import strategies.NoopStrategy;
import strategies.TimeshapeStrategy;
import strategies.TimezoneMapStrategy;

import java.util.ArrayList;
import java.util.List;

public class Main {
    public static void main(String[] args) {
        if (args.length != 1) {
            usageAndExit();
        }

        TimezoneLookupStrategy strategy = selectStrategy(args[0]);
        BenchmarkRunner runner = new BenchmarkRunner(allCases());

        BenchmarkResult result = runner.run(strategy);
        System.out.println(result.toJavaResultLine());
    }

    private static TimezoneLookupStrategy selectStrategy(String mode) {
        switch (mode.toLowerCase(java.util.Locale.ROOT)) {
            case "noop":
                return new NoopStrategy();
            case "timeshape":
            case "timeshape-world":
                return new TimeshapeStrategy("timeshape-world", RegionBounds.WORLD);
            case "timeshape-eurasia":
                return new TimeshapeStrategy("timeshape-eurasia", RegionBounds.EURASIA);
            case "timeshape-eu-ea":
                return new TimeshapeStrategy("timeshape-eu-ea", RegionBounds.EUROPE_EAST_ASIA);
            case "timezonemap":
            case "timezonemap-world":
                return new TimezoneMapStrategy("timezonemap-world", RegionBounds.WORLD);
            case "timezonemap-eurasia":
                return new TimezoneMapStrategy("timezonemap-eurasia", RegionBounds.EURASIA);
            case "timezonemap-eu-ea":
                return new TimezoneMapStrategy("timezonemap-eu-ea", RegionBounds.EUROPE_EAST_ASIA);
            case "latlongtotimezone-world":
                return new LatLongToTimezoneStrategy();
            case "geotimezone-world":
                return new GeoTimezoneStrategy();
            default:
                usageAndExit();
                return null;
        }
    }

    /**
     * All 74 test cases used for timing, per-case status columns, and accuracy scoring.
     * Order must match CsvWriter.TEST_COLUMNS exactly.
     *
     * SET A (precision_normal): Europe + East Asia, land, EXACT mode — primary accuracy metric.
     * SET B (edge_capability): maritime (NON_NULL), small islands (EXACT), near-border (INFO_ONLY).
     */
    private static List<TimezoneTestCase> allCases() {
        List<TimezoneTestCase> cases = new ArrayList<>();

        // ── SET A / A1 — EU centres ────────────────────────────────────────────────
        cases.add(TimezoneTestCase.exact("paris_center",     TestGroup.PRECISION_NORMAL, 48.8566,   2.3522, "Europe/Paris",     "Centre France, cas simple de reference"));
        cases.add(TimezoneTestCase.exact("milan_center",     TestGroup.PRECISION_NORMAL, 45.4642,   9.1900, "Europe/Rome",      "Nord Italie, proche CH/FR mais clairement IT"));
        cases.add(TimezoneTestCase.exact("rome_center",      TestGroup.PRECISION_NORMAL, 41.9028,  12.4964, "Europe/Rome",      "Centre Italie, cas simple"));
        cases.add(TimezoneTestCase.exact("berlin_center",    TestGroup.PRECISION_NORMAL, 52.5200,  13.4050, "Europe/Berlin",    "Centre Allemagne, cas simple"));
        cases.add(TimezoneTestCase.exact("warsaw_center",    TestGroup.PRECISION_NORMAL, 52.2297,  21.0122, "Europe/Warsaw",    "Centre Pologne, cas simple"));
        cases.add(TimezoneTestCase.exact("london_center",    TestGroup.PRECISION_NORMAL, 51.5074,  -0.1278, "Europe/London",    "UK, zone differente Europe continentale"));
        cases.add(TimezoneTestCase.exact("dublin_center",    TestGroup.PRECISION_NORMAL, 53.3498,  -6.2603, "Europe/Dublin",    "Irlande, TZID distinct de London/Paris"));
        cases.add(TimezoneTestCase.exact("madrid_center",    TestGroup.PRECISION_NORMAL, 40.4168,  -3.7038, "Europe/Madrid",    "Espagne continentale, utile face au Portugal"));
        cases.add(TimezoneTestCase.exact("lisbon_center",    TestGroup.PRECISION_NORMAL, 38.7223,  -9.1393, "Europe/Lisbon",    "Portugal, proche Espagne mais TZ differente"));
        cases.add(TimezoneTestCase.exact("athens_center",    TestGroup.PRECISION_NORMAL, 37.9838,  23.7275, "Europe/Athens",    "Europe Est, UTC different Europe centrale"));
        cases.add(TimezoneTestCase.exact("helsinki_center",  TestGroup.PRECISION_NORMAL, 60.1699,  24.9384, "Europe/Helsinki",  "Nord Europe, proche Russie mais clairement FI"));
        cases.add(TimezoneTestCase.exact("moscow_center",    TestGroup.PRECISION_NORMAL, 55.7558,  37.6173, "Europe/Moscow",    "Russie europeenne, zone differente FI/Baltique"));
        cases.add(TimezoneTestCase.exact("zurich_center",    TestGroup.PRECISION_NORMAL, 47.3769,   8.5417, "Europe/Zurich",    "Suisse, proche IT/FR/DE"));
        cases.add(TimezoneTestCase.exact("vienna_center",    TestGroup.PRECISION_NORMAL, 48.2082,  16.3738, "Europe/Vienna",    "Autriche, centre Europe"));
        cases.add(TimezoneTestCase.exact("prague_center",    TestGroup.PRECISION_NORMAL, 50.0755,  14.4378, "Europe/Prague",    "Europe centrale, cas stable"));
        cases.add(TimezoneTestCase.exact("budapest_center",  TestGroup.PRECISION_NORMAL, 47.4979,  19.0402, "Europe/Budapest",  "Europe centrale/est, cas stable"));
        cases.add(TimezoneTestCase.exact("bucharest_center", TestGroup.PRECISION_NORMAL, 44.4268,  26.1025, "Europe/Bucharest", "Europe Est, UTC different Europe centrale"));

        // ── SET A / A2 — EU borders ────────────────────────────────────────────────
        cases.add(TimezoneTestCase.exact("como_it_5km_from_ch",           TestGroup.PRECISION_NORMAL, 45.8081,  9.0852, "Europe/Rome",      "Como IT ~5 km au sud de la frontiere suisse"));
        cases.add(TimezoneTestCase.exact("varese_it_15km_from_ch",        TestGroup.PRECISION_NORMAL, 45.8206,  8.8251, "Europe/Rome",      "Nord Italie ~15 km de la CH, clairement IT"));
        cases.add(TimezoneTestCase.exact("mendrisio_ch_10km_from_it",     TestGroup.PRECISION_NORMAL, 45.8700,  8.9840, "Europe/Zurich",    "Suisse ~10 km cote CH depuis IT, miroir de Como"));
        cases.add(TimezoneTestCase.exact("lugano_ch_25km_from_it",        TestGroup.PRECISION_NORMAL, 46.0037,  8.9511, "Europe/Zurich",    "Suisse italophone, plus loin frontiere, stable"));
        cases.add(TimezoneTestCase.exact("chiasso_ch_border_town",        TestGroup.PRECISION_NORMAL, 45.8320,  9.0315, "Europe/Zurich",    "Ville suisse quasi-frontaliere avec IT"));
        cases.add(TimezoneTestCase.exact("badajoz_es_5km_from_pt",        TestGroup.PRECISION_NORMAL, 38.8794, -6.9707, "Europe/Madrid",    "Espagne ~5 km du Portugal, TZ differente"));
        cases.add(TimezoneTestCase.exact("elvas_pt_10km_from_es",         TestGroup.PRECISION_NORMAL, 38.8810, -7.1635, "Europe/Lisbon",    "Portugal ~10 km Espagne, miroir de Badajoz"));
        cases.add(TimezoneTestCase.exact("hendaye_fr_border_es",          TestGroup.PRECISION_NORMAL, 43.3580, -1.7743, "Europe/Paris",     "France collee a la frontiere espagnole"));
        cases.add(TimezoneTestCase.exact("irun_es_border_fr",             TestGroup.PRECISION_NORMAL, 43.3382, -1.7894, "Europe/Madrid",    "Espagne collee a la frontiere francaise"));
        cases.add(TimezoneTestCase.exact("lappeenranta_fi_30km_from_ru",  TestGroup.PRECISION_NORMAL, 61.0587, 28.1887, "Europe/Helsinki",  "Finlande ~30 km Russie, TZ differente"));
        cases.add(TimezoneTestCase.exact("vyborg_ru_30km_from_fi",        TestGroup.PRECISION_NORMAL, 60.7139, 28.7500, "Europe/Moscow",    "Russie ~30 km Finlande, miroir de Lappeenranta"));
        cases.add(TimezoneTestCase.exact("frankfurt_oder_de_border_pl",   TestGroup.PRECISION_NORMAL, 52.3471, 14.5506, "Europe/Berlin",    "Allemagne frontaliere Pologne, meme offset TZ mais TZID different"));
        cases.add(TimezoneTestCase.exact("slubice_pl_border_de",          TestGroup.PRECISION_NORMAL, 52.3500, 14.5600, "Europe/Warsaw",    "Pologne frontaliere Allemagne, miroir de Frankfurt Oder"));

        // ── SET A / A3 — EA centres ────────────────────────────────────────────────
        cases.add(TimezoneTestCase.exact("tokyo_center",       TestGroup.PRECISION_NORMAL, 35.6762, 139.6503, "Asia/Tokyo",       "Japon, cas principal East Asia"));
        cases.add(TimezoneTestCase.exact("osaka_center",       TestGroup.PRECISION_NORMAL, 34.6937, 135.5023, "Asia/Tokyo",       "Japon ouest, meme TZ que Tokyo"));
        cases.add(TimezoneTestCase.exact("sapporo_center",     TestGroup.PRECISION_NORMAL, 43.0618, 141.3545, "Asia/Tokyo",       "Nord Japon, verifie couverture archipel"));
        cases.add(TimezoneTestCase.exact("seoul_center",       TestGroup.PRECISION_NORMAL, 37.5665, 126.9780, "Asia/Seoul",       "Coree du Sud, cas principal"));
        cases.add(TimezoneTestCase.exact("busan_center",       TestGroup.PRECISION_NORMAL, 35.1796, 129.0756, "Asia/Seoul",       "Sud-est Coree, proche Japon mais TZ Coree"));
        cases.add(TimezoneTestCase.exact("beijing_center",     TestGroup.PRECISION_NORMAL, 39.9042, 116.4074, "Asia/Shanghai",    "Chine nord, TZID Asia/Shanghai couvre toute la Chine"));
        cases.add(TimezoneTestCase.exact("shanghai_center",    TestGroup.PRECISION_NORMAL, 31.2304, 121.4737, "Asia/Shanghai",    "Chine est, cas principal"));
        cases.add(TimezoneTestCase.exact("shenzhen_center",    TestGroup.PRECISION_NORMAL, 22.5431, 114.0579, "Asia/Shanghai",    "Chine continentale proche Hong Kong"));
        cases.add(TimezoneTestCase.exact("hong_kong_center",   TestGroup.PRECISION_NORMAL, 22.3193, 114.1694, "Asia/Hong_Kong",   "Region speciale, TZID different de Shanghai"));
        cases.add(TimezoneTestCase.exact("macau_center",       TestGroup.PRECISION_NORMAL, 22.1987, 113.5439, "Asia/Macau",       "Region speciale, TZID different de Shanghai"));
        cases.add(TimezoneTestCase.exact("taipei_center",      TestGroup.PRECISION_NORMAL, 25.0330, 121.5654, "Asia/Taipei",      "Taiwan, cas principal"));
        cases.add(TimezoneTestCase.exact("kaohsiung_center",   TestGroup.PRECISION_NORMAL, 22.6273, 120.3014, "Asia/Taipei",      "Sud Taiwan, meme TZ que Taipei"));
        cases.add(TimezoneTestCase.exact("ulaanbaatar_center", TestGroup.PRECISION_NORMAL, 47.8864, 106.9057, "Asia/Ulaanbaatar", "Mongolie, utile face Chine/Russie"));
        cases.add(TimezoneTestCase.exact("vladivostok_center", TestGroup.PRECISION_NORMAL, 43.1155, 131.8855, "Asia/Vladivostok", "Extreme-Orient russe, different Chine/Coree/Japon"));

        // ── SET A / A4 — EA borders ────────────────────────────────────────────────
        cases.add(TimezoneTestCase.exact("shenzhen_cn_near_hk",    TestGroup.PRECISION_NORMAL, 22.5431, 114.0579, "Asia/Shanghai",    "Chine continentale au nord de Hong Kong"));
        cases.add(TimezoneTestCase.exact("hong_kong_near_cn",       TestGroup.PRECISION_NORMAL, 22.3193, 114.1694, "Asia/Hong_Kong",   "Miroir Shenzhen, TZID different malgre proximite"));
        cases.add(TimezoneTestCase.exact("zhuhai_cn_near_macau",    TestGroup.PRECISION_NORMAL, 22.2707, 113.5767, "Asia/Shanghai",    "Chine continentale proche Macao"));
        cases.add(TimezoneTestCase.exact("macau_near_cn",           TestGroup.PRECISION_NORMAL, 22.1987, 113.5439, "Asia/Macau",       "Miroir Zhuhai, TZID different de Shanghai"));
        cases.add(TimezoneTestCase.exact("erenhot_cn_near_mn",      TestGroup.PRECISION_NORMAL, 43.6529, 111.9769, "Asia/Shanghai",    "Chine proche frontiere Mongolie"));
        cases.add(TimezoneTestCase.exact("zamyn_uud_mn_near_cn",    TestGroup.PRECISION_NORMAL, 43.7186, 111.9011, "Asia/Ulaanbaatar", "Mongolie proche Chine, miroir d'Erenhot"));
        cases.add(TimezoneTestCase.exact("suifenhe_cn_near_ru",     TestGroup.PRECISION_NORMAL, 44.4167, 131.1500, "Asia/Shanghai",    "Chine proche Russie extreme-orientale"));
        cases.add(TimezoneTestCase.exact("pogranichny_ru_near_cn",  TestGroup.PRECISION_NORMAL, 44.4064, 131.3777, "Asia/Vladivostok", "Russie proche Chine, miroir de Suifenhe"));
        cases.add(TimezoneTestCase.exact("dandong_cn_near_kp",      TestGroup.PRECISION_NORMAL, 40.1243, 124.3950, "Asia/Shanghai",    "Chine proche Coree du Nord, frontiere Yalu"));
        cases.add(TimezoneTestCase.exact("sinuiju_kp_near_cn",      TestGroup.PRECISION_NORMAL, 40.1006, 124.3981, "Asia/Pyongyang",   "Coree du Nord proche Chine, miroir de Dandong"));

        // ── SET B / B1 — maritime NON_NULL ────────────────────────────────────────
        cases.add(TimezoneTestCase.nonNull("mediterranean_between_fr_it", 42.8,   7.8,   "Mer entre France/Italie/Corse, comportement offshore"));
        cases.add(TimezoneTestCase.nonNull("adriatic_between_it_hr",      43.2,  14.0,   "Mer Adriatique, offshore Italie/Croatie"));
        cases.add(TimezoneTestCase.nonNull("english_channel_mid",         50.2,  -1.5,   "Manche entre France et UK"));
        cases.add(TimezoneTestCase.nonNull("north_sea_mid",               56.0,   3.0,   "Mer du Nord, offshore industriel probable"));
        cases.add(TimezoneTestCase.nonNull("baltic_sea_mid",              58.0,  20.0,   "Mer Baltique, proche plusieurs zones Europe"));
        cases.add(TimezoneTestCase.nonNull("east_china_sea_mid",          30.0, 126.0,   "Mer entre Chine/Japon/Coree"));
        cases.add(TimezoneTestCase.nonNull("sea_of_japan_mid",            39.0, 135.0,   "Mer du Japon entre Japon/Coree/Russie"));
        cases.add(TimezoneTestCase.nonNull("pacific_east_of_japan",       35.0, 150.0,   "Pacifique proche Japon, hors eu-ea (lon > 145)"));
        cases.add(TimezoneTestCase.nonNull("south_china_sea_mid",         15.0, 115.0,   "Mer de Chine meridionale, hors eu-ea (lat < 20)"));

        // ── SET B / B2 — small islands EXACT ──────────────────────────────────────
        cases.add(TimezoneTestCase.exact("jersey_island",       TestGroup.EDGE_CAPABILITY, 49.2144,  -2.1313, "Europe/Jersey",      "Petite ile, TZID specifique Jersey"));
        cases.add(TimezoneTestCase.exact("guernsey_island",     TestGroup.EDGE_CAPABILITY, 49.4542,  -2.5813, "Europe/Guernsey",    "Petite ile proche UK/France"));
        cases.add(TimezoneTestCase.exact("isle_of_man",         TestGroup.EDGE_CAPABILITY, 54.2361,  -4.5481, "Europe/Isle_of_Man", "Ile avec TZID IANA propre"));
        cases.add(TimezoneTestCase.exact("okinawa_jp",          TestGroup.EDGE_CAPABILITY, 26.2124, 127.6809, "Asia/Tokyo",         "Ile japonaise eloignee du Japon principal"));
        cases.add(TimezoneTestCase.exact("jeju_kr",             TestGroup.EDGE_CAPABILITY, 33.4996, 126.5312, "Asia/Seoul",         "Ile coreenne, utile East Asia"));
        cases.add(TimezoneTestCase.exact("kinmen_tw_near_cn",   TestGroup.EDGE_CAPABILITY, 24.4321, 118.3171, "Asia/Taipei",        "Ile taiwanaise ~5 km Chine continentale"));

        // ── SET B / B3 — near-border INFO_ONLY ────────────────────────────────────
        cases.add(TimezoneTestCase.infoOnly("italy_switzerland_exactish_border", 45.8380,   9.0300, "Frontiere IT/CH, polygones simplifies peuvent changer le cote"));
        cases.add(TimezoneTestCase.infoOnly("spain_portugal_exactish_border",    38.8800,  -7.0300, "Frontiere ES/PT, zone ambigue selon precision dataset"));
        cases.add(TimezoneTestCase.infoOnly("france_spain_exactish_border",      43.3400,  -1.7800, "Frontiere FR/ES proche Hendaye/Irun"));
        cases.add(TimezoneTestCase.infoOnly("china_hongkong_exactish_border",    22.5300, 114.1100, "Frontiere Shenzhen/HK, administrative tres fine"));
        cases.add(TimezoneTestCase.infoOnly("china_mongolia_exactish_border",    43.6800, 111.9500, "Frontiere CN/MN, sensible aux polygones"));

        if (cases.size() != CsvWriter.TEST_COLUMNS.size()) {
            throw new IllegalStateException(
                "Case count " + cases.size() + " != TEST_COLUMNS size " + CsvWriter.TEST_COLUMNS.size());
        }
        for (int i = 0; i < cases.size(); i++) {
            if (!cases.get(i).getLabel().equals(CsvWriter.TEST_COLUMNS.get(i))) {
                throw new IllegalStateException(
                    "Case order mismatch at position " + i
                    + ": case=" + cases.get(i).getLabel()
                    + " column=" + CsvWriter.TEST_COLUMNS.get(i));
            }
        }
        return cases;
    }

    private static void usageAndExit() {
        System.err.println("Usage: java -cp <classpath> Main noop|timeshape-world|timeshape-eurasia|timeshape-eu-ea|timezonemap-world|timezonemap-eurasia|timezonemap-eu-ea|latlongtotimezone-world|geotimezone-world");
        System.err.println("Aliases: timeshape -> timeshape-world, timezonemap -> timezonemap-world");
        System.exit(2);
    }
}
