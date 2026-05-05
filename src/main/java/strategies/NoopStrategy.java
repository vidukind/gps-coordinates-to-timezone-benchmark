package strategies;

import benchmark.TimezoneLookupStrategy;

public class NoopStrategy implements TimezoneLookupStrategy {

    @Override
    public String name() {
        return "noop";
    }

    @Override
    public void initialize() {
    }

    @Override
    public boolean supports(double latitude, double longitude) {
        return false;
    }

    @Override
    public String lookup(double latitude, double longitude) {
        return null;
    }

    @Override
    public void cleanup() {
    }
}
