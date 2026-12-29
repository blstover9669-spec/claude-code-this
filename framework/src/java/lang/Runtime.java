package java.lang;
import java.io.*;
public class Runtime {
    private static final Runtime the = new Runtime();
    private Runtime() {}
    public static Runtime getRuntime() { return the; }
    public Process exec(String c) throws IOException { throw new IOException("Cannot run programs on SansasOS"); } public Process exec(String[] c) throws IOException { return exec(""); } public Process exec(String c, String[] e) throws IOException { return exec(""); } public Process exec(String[] c, String[] e) throws IOException { return exec(""); } public Process exec(String[] c, String[] e, File d) throws IOException { return exec(""); } public Process exec(String c, String[] e, File d) throws IOException { return exec(""); }
    public native void exit(int code); public void halt(int c) { exit(c); }
    public void load(String p) { throw new UnsatisfiedLinkError("This app needs a native library (" + p + "), which SansasOS cannot run"); }
    public void loadLibrary(String n) { throw new UnsatisfiedLinkError("This app needs the native library lib" + n + ".so, which SansasOS cannot run"); }
    void loadLibrary(String n, ClassLoader l) { if (l == null || SYS.contains(' ' + n + ' ')) return; loadLibrary(n); }
    private static final String SYS = " media_jni soundpool android android_runtime jnigraphics compiler_rt webviewchromium_loader log z m c ";        // what these do is part of the system here void load(String p, ClassLoader l) { load(p); }
    public void gc() { System.gc(); } public void runFinalization() {} public static void runFinalizersOnExit(boolean r) {}
    public native long freeMemory(); public native long totalMemory(); public native long maxMemory(); public int availableProcessors() { return 1; }
    public void traceInstructions(boolean e) {} public void traceMethodCalls(boolean e) {} public void addShutdownHook(Thread t) {} public boolean removeShutdownHook(Thread t) { return true; }
    public InputStream getLocalizedInputStream(InputStream s) { return s; } public OutputStream getLocalizedOutputStream(OutputStream s) { return s; }
}
