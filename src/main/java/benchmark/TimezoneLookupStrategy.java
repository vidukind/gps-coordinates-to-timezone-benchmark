package benchmark;

public interface TimezoneLookupStrategy {

    String name();

    void initialize();

    String lookup(double latitude, double longitude);

    default boolean supports(double latitude, double longitude) {
        return true;
    }

    default void cleanup() {
    }
}
