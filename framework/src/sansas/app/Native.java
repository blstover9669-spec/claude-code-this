package sansas.app;
/** What the system services need from the SansasOS kernel. */
final class Native {
    static native int winAdd(int type, int parent, boolean media);
    static native boolean winPlace(int id, int x, int y, int w, int h, boolean visible, boolean opaque, float alpha, float dim);      // true: the window got a new, empty surface
    static native long winSurface(int id);
    static native void winRemove(int id);
    static native void keyboard(boolean on);
    static native void lightBars(boolean on);
    static native void close();                                     // no activity left
    static native void crash(String text);
    static native void message(String text);                        // the phone's own short message
    static native boolean open(String link);                        // hand a link to the phone; false = nothing can open it
    static native byte[] certificate(String apk);
    static native int online();                                     // 2 = connected
    static native int permission(String name);                      // 0 = granted
    static native int volume(int set);                             // 0..15; -1 only asks
    private Native() {}
}
