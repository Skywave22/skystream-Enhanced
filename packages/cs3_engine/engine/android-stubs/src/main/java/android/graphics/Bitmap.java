package android.graphics;

/**
 * A decoded image. The desktop engine never renders pixels — Flutter draws —
 * so this holds nothing; extensions that ask for a tile get a token with the
 * dimensions they would have had (0), never a null they did not expect.
 */
public class Bitmap {
    public int getWidth() { return 0; }
    public int getHeight() { return 0; }
    public boolean isRecycled() { return false; }
    public void recycle() {}
}
