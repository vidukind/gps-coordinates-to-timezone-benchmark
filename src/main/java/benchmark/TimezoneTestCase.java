package benchmark;

public class TimezoneTestCase {
    private final String label;
    private final double latitude;
    private final double longitude;
    private final String expectedTimezone;

    public TimezoneTestCase(String label, double latitude, double longitude, String expectedTimezone) {
        this.label = label;
        this.latitude = latitude;
        this.longitude = longitude;
        this.expectedTimezone = expectedTimezone;
    }

    public String getLabel() {
        return label;
    }

    public double getLatitude() {
        return latitude;
    }

    public double getLongitude() {
        return longitude;
    }

    public String getExpectedTimezone() {
        return expectedTimezone;
    }
}
