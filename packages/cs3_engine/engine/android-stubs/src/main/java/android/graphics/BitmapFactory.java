package android.graphics;

import java.io.InputStream;

/** Decoding is a no-op on the JVM: see {@link Bitmap}. */
public class BitmapFactory {
    protected BitmapFactory() {}

    public static Bitmap decodeStream(InputStream is) { return is == null ? null : new Bitmap(); }
    public static Bitmap decodeByteArray(byte[] data, int offset, int length) {
        return data == null ? null : new Bitmap();
    }
    public static Bitmap decodeFile(String pathName) { return pathName == null ? null : new Bitmap(); }
}
