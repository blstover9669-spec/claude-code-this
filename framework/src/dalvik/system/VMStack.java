package dalvik.system;
public final class VMStack {
    private static native boolean fromApp(int depth);     // does the frame that many calls up belong to the APK?
    public static ClassLoader getCallingClassLoader() { return fromApp(2) ? ClassLoader.getSystemClassLoader() : null; }
    public static native Class<?> getStackClass(int depth);
    public static Class<?> getStackClass1() { return getStackClass(2); } public static Class<?> getStackClass2() { return getStackClass(3); }
    public static ClassLoader getClosestUserClassLoader(ClassLoader a, ClassLoader b) { return ClassLoader.getSystemClassLoader(); }
    public static StackTraceElement[] getThreadStackTrace(Thread t) { return t == Thread.currentThread() ? new Throwable().getStackTrace() : new StackTraceElement[0]; }
    public static int fillStackTraceElements(Thread t, StackTraceElement[] s) { return 0; }
}
