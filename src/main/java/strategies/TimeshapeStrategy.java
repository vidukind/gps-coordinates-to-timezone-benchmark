package strategies;

import benchmark.RegionBounds;
import benchmark.TimezoneLookupStrategy;
import net.iakovlev.timeshape.TimeZoneEngine;

public class TimeshapeStrategy implements TimezoneLookupStrategy {
    private final String name;
    private final RegionBounds bounds;
    private TimeZoneEngine engine;

    public TimeshapeStrategy(String name, RegionBounds bounds) {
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
            engine = TimeZoneEngine.initialize();
        } else {
            engine = TimeZoneEngine.initialize(
                    bounds.getMinLatitude(),
                    bounds.getMinLongitude(),
                    bounds.getMaxLatitude(),
                    bounds.getMaxLongitude(),
                    false);
        }
    }

    @Override
    public String lookup(double latitude, double longitude) {
        if (engine == null) {
            throw new IllegalStateException("TimeshapeStrategy is not initialized");
        }
        return engine.query(latitude, longitude)
                .map(java.time.ZoneId::getId)
                .orElse(null);
    }

    @Override
    public boolean supports(double latitude, double longitude) {
        return bounds.contains(latitude, longitude);
    }

    @Override
    public void cleanup() {
        engine = null;
    }
}
