package android.content.pm;

import android.content.Intent;
import dev.akash.cs3engine.stubs.StubEnv;
import java.util.ArrayList;
import java.util.List;

/**
 * The installed packages: the engine's own, as CloudStream's app. Its launch intent is what extensions
 * restart the app with; nothing else is installed.
 */
public class PackageManager {
    public static final int PERMISSION_GRANTED = 0;
    public static final int PERMISSION_DENIED = -1;
    public static final int GET_META_DATA = 0x00000080;

    /** The activity a restart names: CloudStream's, which the engine's context is. */
    private static final String LAUNCH_ACTIVITY = "com.lagradost.cloudstream3.MainActivity";

    public static class NameNotFoundException extends Exception {
        public NameNotFoundException() {}

        public NameNotFoundException(String name) {
            super(name);
        }
    }

    private static boolean isOwn(String packageName) {
        return StubEnv.packageName().equals(packageName);
    }

    public Intent getLaunchIntentForPackage(String packageName) {
        if (!isOwn(packageName)) return null;
        Intent intent = new Intent(Intent.ACTION_MAIN);
        intent.addCategory(Intent.CATEGORY_LAUNCHER);
        intent.setClassName(packageName, LAUNCH_ACTIVITY);
        intent.setPackage(packageName);
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        return intent;
    }

    public PackageInfo getPackageInfo(String packageName, int flags) throws NameNotFoundException {
        if (!isOwn(packageName)) throw new NameNotFoundException(packageName);
        PackageInfo info = new PackageInfo();
        info.packageName = packageName;
        info.versionName = "1.0";
        info.versionCode = 1;
        info.applicationInfo = getApplicationInfo(packageName, flags);
        return info;
    }

    public ApplicationInfo getApplicationInfo(String packageName, int flags) throws NameNotFoundException {
        if (!isOwn(packageName)) throw new NameNotFoundException(packageName);
        ApplicationInfo info = new ApplicationInfo();
        info.packageName = packageName;
        info.dataDir = StubEnv.root().getAbsolutePath();
        return info;
    }

    public CharSequence getApplicationLabel(ApplicationInfo info) { return info.loadLabel(this); }

    /**
     * Reads an uninstalled APK's manifest — the Aniyomi engine's readManifest
     * path: package name, version, label and the &lt;meta-data&gt; the source class
     * rides on. Parses the binary XML with the same {@link Axml} the resource
     * readers use; a file that is not an installable package answers null, as
     * Android does.
     */
    public PackageInfo getPackageArchiveInfo(String archivePath, int flags) {
        try (java.util.zip.ZipFile zip = new java.util.zip.ZipFile(archivePath)) {
            java.util.zip.ZipEntry entry = zip.getEntry("AndroidManifest.xml");
            if (entry == null) return null;
            byte[] bytes;
            try (java.io.InputStream in = zip.getInputStream(entry)) {
                bytes = in.readAllBytes();
            }
            dev.akash.cs3engine.stubs.Axml axml = new dev.akash.cs3engine.stubs.Axml(bytes);
            PackageInfo info = new PackageInfo();
            ApplicationInfo app = new ApplicationInfo();
            android.os.Bundle metaData = new android.os.Bundle();
            app.metaData = metaData;
            info.applicationInfo = app;
            int event = axml.getEventType();
            boolean inApplication = false;
            while (event != org.xmlpull.v1.XmlPullParser.END_DOCUMENT) {
                if (event == org.xmlpull.v1.XmlPullParser.START_TAG) {
                    String tag = axml.getName();
                    if ("manifest".equals(tag)) {
                        dev.akash.cs3engine.stubs.Axml.Attribute pkg = axml.attribute("", "package");
                        if (pkg != null) info.packageName = pkg.value();
                        dev.akash.cs3engine.stubs.Axml.Attribute version = axml.attribute(AxmlNs, "versionName");
                        if (version != null) info.versionName = version.value();
                    } else if ("application".equals(tag)) {
                        inApplication = true;
                        dev.akash.cs3engine.stubs.Axml.Attribute label = axml.attribute(AxmlNs, "label");
                        if (label != null) app.nonLocalizedLabel = label.value();
                    } else if (inApplication && "meta-data".equals(tag)) {
                        dev.akash.cs3engine.stubs.Axml.Attribute name = axml.attribute(AxmlNs, "name");
                        dev.akash.cs3engine.stubs.Axml.Attribute value = axml.attribute(AxmlNs, "value");
                        if (name != null && value != null) {
                            String text = value.value();
                            try {
                                metaData.putInt(name.value(), Integer.parseInt(text));
                            } catch (NumberFormatException notAnInt) {
                                metaData.putString(name.value(), text);
                            }
                        }
                    }
                } else if (event == org.xmlpull.v1.XmlPullParser.END_TAG
                        && "application".equals(axml.getName())) {
                    inApplication = false;
                }
                event = axml.next();
            }
            if (info.packageName == null) return null;
            return info;
        } catch (Exception notAnApk) {
            return null;
        }
    }

    private static final String AxmlNs = "http://schemas.android.com/apk/res/android";
    public List<PackageInfo> getInstalledPackages(int flags) { return new ArrayList<>(); }
    public boolean hasSystemFeature(String featureName) { return false; }
    public int checkPermission(String permName, String packageName) { return PERMISSION_GRANTED; }
}
