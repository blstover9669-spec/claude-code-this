package java.lang;
import java.io.*;
import java.nio.channels.Channel;
import java.util.*;
public final class System {
    public static final InputStream in = new ByteArrayInputStream(new byte[0]);
    public static PrintStream out = new PrintStream(new Log(), true), err = new PrintStream(new Log(), true);
    private static final Properties props = new Properties(); private static SecurityManager sm;
    static {
        String[] p = { "java.vm.name", "Sansas", "java.vm.version", "2.1.0", "java.vm.vendor", "SansasOS", "java.vendor", "The Android Project", "java.version", "0", "java.specification.version", "0.9", "java.class.version", "50.0", "java.vm.specification.version", "0.9", "java.home", "/system", "java.class.path", ".", "java.library.path", "/system/lib", "java.io.tmpdir", "/data/user/tmp",
            "os.name", "Linux", "os.version", "3.10", "os.arch", "i686", "user.dir", "/", "user.home", "/data", "user.name", "phone", "file.separator", "/", "path.separator", ":", "line.separator", "\n", "file.encoding", "UTF-8", "user.language", "en", "user.region", "US", "android.vm.dexfile", "true", "http.agent", "Dalvik/2.1.0 (Linux; U; Android 6.0.1; SansasOS)" };
        for (int i = 0; i < p.length; i += 2) props.setProperty(p[i], p[i + 1]);
    }
    private System() {}
    private static final class Log extends OutputStream { private final byte[] b = new byte[400]; private int n; public synchronized void write(int c) { if (c == '\n' || n == b.length) { print(b, n); n = 0; if (c == '\n') return; } b[n++] = (byte) c; } }
    private static native void print(byte[] b, int n);
    public static native void arraycopy(Object s, int sp, Object d, int dp, int n);
    public static native void arraycopy(char[] s, int a, char[] d, int b, int n); public static native void arraycopy(byte[] s, int a, byte[] d, int b, int n); public static native void arraycopy(short[] s, int a, short[] d, int b, int n); public static native void arraycopy(int[] s, int a, int[] d, int b, int n); public static native void arraycopy(long[] s, int a, long[] d, int b, int n); public static native void arraycopy(float[] s, int a, float[] d, int b, int n); public static native void arraycopy(double[] s, int a, double[] d, int b, int n); public static native void arraycopy(boolean[] s, int a, boolean[] d, int b, int n);
    public static native long currentTimeMillis();
    public static native long nanoTime();
    public static native int identityHashCode(Object o);
    public static native void gc();
    public static void exit(int c) { Runtime.getRuntime().exit(c); }
    public static void runFinalization() {} public static void runFinalizersOnExit(boolean f) {}
    public static void setIn(InputStream i) {} public static void setOut(PrintStream p) { out = p; } public static void setErr(PrintStream p) { err = p; }
    public static String getenv(String n) { return "ANDROID_ROOT".equals(n) ? "/system" : "ANDROID_DATA".equals(n) ? "/data" : "EXTERNAL_STORAGE".equals(n) ? "/data" : "ANDROID_STORAGE".equals(n) ? "/data" : null; }
    public static Map<String, String> getenv() { return Collections.<String, String>emptyMap(); }
    public static Channel inheritedChannel() { return null; }
    public static Properties getProperties() { return props; } public static void setProperties(Properties p) {}
    public static String getProperty(String n) { return getProperty(n, null); }
    public static String getProperty(String n, String d) { if (n == null) throw new NullPointerException("propertyName == null"); if (n.isEmpty()) throw new IllegalArgumentException("propertyName is empty"); return props.getProperty(n, d); }
    public static String setProperty(String n, String v) { return (String) props.setProperty(n, v); } public static String clearProperty(String n) { return (String) props.remove(n); }
    public static String lineSeparator() { return "\n"; }
    public static SecurityManager getSecurityManager() { return null; } public static void setSecurityManager(SecurityManager s) { if (s != null) throw new SecurityException(); }
    public static void load(String p) { Runtime.getRuntime().load(p); } public static void loadLibrary(String n) { Runtime.getRuntime().loadLibrary(n, dalvik.system.VMStack.getCallingClassLoader()); } public static String mapLibraryName(String n) { return "lib" + n + ".so"; }
    public static void logE(String m) { err.println(m); } public static void logE(String m, Throwable t) { err.println(m); t.printStackTrace(); } public static void logI(String m) { out.println(m); } public static void logI(String m, Throwable t) { out.println(m); } public static void logW(String m) { out.println(m); } public static void logW(String m, Throwable t) { out.println(m); }
}
