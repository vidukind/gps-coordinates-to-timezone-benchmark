package strategies;

import benchmark.TimezoneLookupStrategy;
import com.moodysalem.TimezoneMapper;

public class LatLongToTimezoneStrategy implements TimezoneLookupStrategy {

    @Override
    public String name() {
        return "latlongtotimezone-world";
    }

    @Override
    public void initialize() {
        // Force static class loading and polygon array initialization.
        TimezoneMapper.tzNameAt(0, 0);
    }

    @Override
    public String lookup(double latitude, double longitude) {
        return TimezoneMapper.tzNameAt(latitude, longitude);
    }

    @Override
    public void cleanup() {
    }
}
