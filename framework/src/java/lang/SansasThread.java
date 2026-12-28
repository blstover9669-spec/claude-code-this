package java.lang;
/** Called by the virtual machine when a Java thread starts and ends. */
final class SansasThread {
    static void end(Thread t, Throwable e) {
        try { if (e != null) { Thread.UncaughtExceptionHandler h = t.getUncaughtExceptionHandler(); if (h != null) h.uncaughtException(t, e); } } catch (Throwable x) { }
        ThreadGroup g = t.group; if (g != null) g.removeThread(t);
        done(t);
    }
    static native void done(Thread t);                    // clears the native peer and wakes threads in join()
    static Thread main() { return new Thread(ThreadGroup.mainThreadGroup, "main", 5, false); }
    static Thread attached(String n) { return new Thread(ThreadGroup.systemThreadGroup, n, 5, true); }
}
