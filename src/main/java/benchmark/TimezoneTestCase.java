package benchmark;

public class TimezoneTestCase {

    public enum ExpectedMode { EXACT, NON_NULL, INFO_ONLY }
    public enum TestGroup    { PRECISION_NORMAL, EDGE_CAPABILITY }

    private final String label;
    private final TestGroup group;
    private final double latitude;
    private final double longitude;
    private final ExpectedMode expectedMode;
    private final String expectedTimezone;
    private final String description;

    /** SET A and SET B islands: pass iff actual.equals(expectedTz). */
    public static TimezoneTestCase exact(String label, TestGroup group,
            double lat, double lon, String expectedTz, String description) {
        return new TimezoneTestCase(label, group, lat, lon,
                ExpectedMode.EXACT, expectedTz, description);
    }

    /** SET B maritime: pass iff actual != null. */
    public static TimezoneTestCase nonNull(String label,
            double lat, double lon, String description) {
        return new TimezoneTestCase(label, TestGroup.EDGE_CAPABILITY, lat, lon,
                ExpectedMode.NON_NULL, null, description);
    }

    /** SET B near-border: result logged only, never counted in any score. */
    public static TimezoneTestCase infoOnly(String label,
            double lat, double lon, String description) {
        return new TimezoneTestCase(label, TestGroup.EDGE_CAPABILITY, lat, lon,
                ExpectedMode.INFO_ONLY, null, description);
    }

    private TimezoneTestCase(String label, TestGroup group, double lat, double lon,
            ExpectedMode mode, String expectedTz, String description) {
        this.label = label;
        this.group = group;
        this.latitude = lat;
        this.longitude = lon;
        this.expectedMode = mode;
        this.expectedTimezone = expectedTz;
        this.description = description;
    }

    public String getLabel()             { return label; }
    public TestGroup getGroup()          { return group; }
    public double getLatitude()          { return latitude; }
    public double getLongitude()         { return longitude; }
    public ExpectedMode getExpectedMode(){ return expectedMode; }
    public String getExpectedTimezone()  { return expectedTimezone; }
    public String getDescription()       { return description; }
}
