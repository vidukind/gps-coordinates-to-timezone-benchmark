import benchmark.BenchmarkResult;
import benchmark.BenchmarkRunner;
import benchmark.CsvWriter;
import benchmark.RegionBounds;
import benchmark.TimezoneLookupStrategy;
import benchmark.TimezoneTestCase;
import strategies.GeoTimezoneStrategy;
import strategies.LatLongToTimezoneStrategy;
import strategies.NoopStrategy;
import strategies.TimeshapeStrategy;
import strategies.TimezoneMapStrategy;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

public class Main {
    public static void main(String[] args) {
        if (args.length != 1) {
            usageAndExit();
        }

        TimezoneLookupStrategy strategy = selectStrategy(args[0]);
        BenchmarkRunner runner = new BenchmarkRunner(testCases(), accuracyCases());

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
            case "timezonemap":
            case "timezonemap-world":
                return new TimezoneMapStrategy("timezonemap-world", RegionBounds.WORLD);
            case "timezonemap-eurasia":
                return new TimezoneMapStrategy("timezonemap-eurasia", RegionBounds.EURASIA);
            case "timeshape-eu-ea":
                return new TimeshapeStrategy("timeshape-eu-ea", RegionBounds.EUROPE_EAST_ASIA);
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

    private static List<TimezoneTestCase> testCases() {
        List<TimezoneTestCase> cases = new ArrayList<>();

        // Timezone borders — nearby points with different TZs
        cases.add(new TimezoneTestCase("col_du_pourtalet_fr", 42.865, -0.540, "Europe/Paris"));   // French side of Pyrenees pass
        cases.add(new TimezoneTestCase("col_du_pourtalet_es", 42.845, -0.540, "Europe/Madrid"));  // Spanish side, ~2 km south
        cases.add(new TimezoneTestCase("blagoveshchensk_ru",  50.283, 127.541, "Asia/Yakutsk"));  // Russian bank of Amur River
        cases.add(new TimezoneTestCase("heihe_cn",            50.244, 127.489, "Asia/Shanghai")); // Chinese bank, ~1 km across
        cases.add(new TimezoneTestCase("indiana_us",          39.768, -86.158, "America/Indiana/Indianapolis")); // UTC-5, no DST
        cases.add(new TimezoneTestCase("arizona_us",          33.448, -112.074, "America/Phoenix")); // UTC-7, no DST

        // Small islands & enclaves
        cases.add(new TimezoneTestCase("lord_howe_au",  -31.556,  159.077, "Australia/Lord_Howe")); // UTC+10:30/+11, 350 inhabitants
        cases.add(new TimezoneTestCase("chatham_nz",    -43.950, -176.560, "Pacific/Chatham"));     // UTC+12:45/+13:45
        cases.add(new TimezoneTestCase("reunion_fr",    -21.115,   55.536, "Indian/Reunion"));
        cases.add(new TimezoneTestCase("canary_es",      28.124,  -15.436, "Atlantic/Canary"));
        cases.add(new TimezoneTestCase("llivia_es",      42.467,    1.985, "Europe/Madrid"));       // Spanish enclave inside France

        // Coastal / ambiguous (open sea — null expected, but some libs may return land TZ)
        cases.add(new TimezoneTestCase("english_channel",    51.000,   1.500, null));
        cases.add(new TimezoneTestCase("strait_of_malacca",   2.500, 101.000, null));
        cases.add(new TimezoneTestCase("cape_town_offshore", -34.100,  18.400, null));

        // Open ocean (null expected — no timezone should apply)
        cases.add(new TimezoneTestCase("atlantic_equator",   0.0,  -25.0, null));
        cases.add(new TimezoneTestCase("north_pacific",     20.0, -150.0, null));
        cases.add(new TimezoneTestCase("indian_ocean",     -15.0,   70.0, null));
        cases.add(new TimezoneTestCase("arctic",            89.0,    0.0, null));
        cases.add(new TimezoneTestCase("southern_ocean",   -55.0,  -60.0, null));
        cases.add(new TimezoneTestCase("north_sea",         57.0,    3.0, null));

        if (cases.size() != CsvWriter.TEST_COLUMNS.size()) {
            throw new IllegalStateException("Test case count does not match CSV test columns");
        }
        for (int i = 0; i < cases.size(); i++) {
            if (!cases.get(i).getLabel().equals(CsvWriter.TEST_COLUMNS.get(i))) {
                throw new IllegalStateException("Test case order does not match CSV test columns");
            }
        }
        return cases;
    }

    private static List<TimezoneTestCase> accuracyCases() {
        // Fixed set within eu-ea bounds (lat 20-72, lon -25 to 145) — all strategies attempt all cases
        return Arrays.asList(
            // Large cities — easy baseline
            new TimezoneTestCase("acc_paris",    48.857,   2.352, "Europe/Paris"),
            new TimezoneTestCase("acc_berlin",   52.520,  13.405, "Europe/Berlin"),
            new TimezoneTestCase("acc_tokyo",    35.676, 139.650, "Asia/Tokyo"),
            new TimezoneTestCase("acc_shanghai", 31.230, 121.474, "Asia/Shanghai"),
            new TimezoneTestCase("acc_seoul",    37.567, 126.978, "Asia/Seoul"),
            new TimezoneTestCase("acc_delhi",    28.614,  77.209, "Asia/Kolkata"),
            new TimezoneTestCase("acc_istanbul", 41.008,  28.978, "Europe/Istanbul"),
            // Border cases — hard
            new TimezoneTestCase("acc_pyrenees_fr", 42.865, -0.540, "Europe/Paris"),
            new TimezoneTestCase("acc_pyrenees_es", 42.845, -0.540, "Europe/Madrid"),
            new TimezoneTestCase("acc_amur_ru",     50.283, 127.541, "Asia/Yakutsk"),
            new TimezoneTestCase("acc_amur_cn",     50.244, 127.489, "Asia/Shanghai"),
            // Small islands & enclaves
            new TimezoneTestCase("acc_llivia",   42.467,   1.985, "Europe/Madrid"),  // Spanish enclave inside France
            new TimezoneTestCase("acc_canary",   28.124, -15.436, "Atlantic/Canary"),
            new TimezoneTestCase("acc_chiasso",  45.832,   9.031, "Europe/Zurich"),  // CH 200m from IT border
            new TimezoneTestCase("acc_como",     45.808,   9.085, "Europe/Rome")     // IT 200m from CH border
        );
    }

    private static void usageAndExit() {
        System.err.println("Usage: java -cp <classpath> Main noop|timeshape-world|timeshape-eurasia|timeshape-eu-ea|timezonemap-world|timezonemap-eurasia|timezonemap-eu-ea");
        System.err.println("Aliases: timeshape -> timeshape-world, timezonemap -> timezonemap-world");
        System.exit(2);
    }
}
