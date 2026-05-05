package strategies;

import benchmark.TimezoneLookupStrategy;
import com.github.bfsmith.geotimezone.TimeZoneLookup;
import com.github.bfsmith.geotimezone.TimeZoneResult;

public class GeoTimezoneStrategy implements TimezoneLookupStrategy {
    private TimeZoneLookup lookup;

    @Override
    public String name() {
        return "geotimezone-world";
    }

    @Override
    public void initialize() {
        lookup = new TimeZoneLookup();
    }

    @Override
    public String lookup(double latitude, double longitude) {
        TimeZoneResult result = lookup.getTimeZone(latitude, longitude);
        return result == null ? null : result.getResult();
    }

    @Override
    public void cleanup() {
        lookup = null;
    }
}
