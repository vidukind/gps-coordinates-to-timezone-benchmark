package benchmark;

import org.openjdk.jol.info.GraphLayout;

public final class JolUtils {
    private JolUtils() {
    }

    public static long deepSize(Object obj) {
        try {
            return GraphLayout.parseInstance(obj).totalSize();
        } catch (Exception e) {
            return -1L;
        }
    }
}
