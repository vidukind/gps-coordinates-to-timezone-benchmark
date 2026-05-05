package benchmark;

public class RegionBounds {
    public static final RegionBounds WORLD = new RegionBounds("world", -90.0, -180.0, 90.0, 180.0);
    public static final RegionBounds EURASIA = new RegionBounds("eurasia", -10.0, -25.0, 72.0, 180.0);
    // Europe (lon -25 to +40) + East Asia (lon 73 to 145), joined into one box (lat 20–72, lon -25–145).
    // Excludes Americas, Pacific islands, Australia, most sub-Saharan Africa.
    public static final RegionBounds EUROPE_EAST_ASIA = new RegionBounds("europe-east-asia", 20.0, -25.0, 72.0, 145.0);

    private final String label;
    private final double minLatitude;
    private final double minLongitude;
    private final double maxLatitude;
    private final double maxLongitude;

    public RegionBounds(String label, double minLatitude, double minLongitude, double maxLatitude, double maxLongitude) {
        this.label = label;
        this.minLatitude = minLatitude;
        this.minLongitude = minLongitude;
        this.maxLatitude = maxLatitude;
        this.maxLongitude = maxLongitude;
    }

    public String getLabel() {
        return label;
    }

    public double getMinLatitude() {
        return minLatitude;
    }

    public double getMinLongitude() {
        return minLongitude;
    }

    public double getMaxLatitude() {
        return maxLatitude;
    }

    public double getMaxLongitude() {
        return maxLongitude;
    }

    public boolean isWorld() {
        return this == WORLD || ("world".equals(label)
                && minLatitude == -90.0 && minLongitude == -180.0
                && maxLatitude == 90.0 && maxLongitude == 180.0);
    }

    public boolean contains(double latitude, double longitude) {
        return latitude >= minLatitude && latitude <= maxLatitude
                && longitude >= minLongitude && longitude <= maxLongitude;
    }
}
