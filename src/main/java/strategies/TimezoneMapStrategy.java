package strategies;

import benchmark.RegionBounds;
import benchmark.TimezoneLookupStrategy;
import us.dustinj.timezonemap.TimeZone;
import us.dustinj.timezonemap.TimeZoneMap;

public class TimezoneMapStrategy implements TimezoneLookupStrategy {
    private final String name;
    private final RegionBounds bounds;
    private TimeZoneMap map;

    public TimezoneMapStrategy(String name, RegionBounds bounds) {
        this.name = name;
        this.bounds = bounds;
    }

    @Override
    public String name() {
        return name;
    }

    @Override
    public void initialize() {
        if (bounds.isWorld()) {
            map = TimeZoneMap.forEverywhere();
        } else {
            map = TimeZoneMap.forRegion(
                    bounds.getMinLatitude(),
                    bounds.getMinLongitude(),
                    bounds.getMaxLatitude(),
                    bounds.getMaxLongitude());
        }
    }

    @Override
    public String lookup(double latitude, double longitude) {
        if (map == null) {
            throw new IllegalStateException("TimezoneMapStrategy is not initialized");
        }
        TimeZone timeZone = map.getOverlappingTimeZone(latitude, longitude);
        return timeZone == null ? null : timeZone.getZoneId();
    }

    @Override
    public boolean supports(double latitude, double longitude) {
        return bounds.contains(latitude, longitude);
    }

    @Override
    public void cleanup() {
        map = null;
    }
}
