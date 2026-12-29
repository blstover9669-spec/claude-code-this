package sansas.app;
import android.app.*; import android.content.*; import android.content.res.*; import android.os.*; import android.util.*; import android.view.*; import java.util.*;

/** Starts an APK: Android's own ActivityThread runs the app, our services stand in for the system. */
public final class Main {
    static int W, H, areaH; static final int DPI = 240; static String pkg, apk; static Handler h; static ActivityThread thread; private static long down; private static Windows.Win target;
    static DisplayInfo display() {
        DisplayInfo d = new DisplayInfo(); d.type = 1; d.name = "Screen"; d.uniqueId = "local:0"; d.appWidth = d.logicalWidth = W; d.appHeight = d.logicalHeight = H; d.smallestNominalAppWidth = d.smallestNominalAppHeight = Math.min(W, H); d.largestNominalAppWidth = d.largestNominalAppHeight = Math.max(W, H); d.logicalDensityDpi = DPI; d.physicalXDpi = d.physicalYDpi = DPI; d.modeId = d.defaultModeId = 1; d.supportedModes = new Display.Mode[] { new Display.Mode(1, W, H, 60f) }; d.supportedColorTransforms = new Display.ColorTransform[0]; d.state = Display.STATE_ON; return d;
    }
    static Configuration config() {
        Configuration c = new Configuration(); c.setToDefaults(); c.fontScale = 1; c.locale = new Locale("en", "US"); c.densityDpi = DPI; c.screenWidthDp = W * 160 / DPI; c.screenHeightDp = H * 160 / DPI; c.smallestScreenWidthDp = Math.min(c.screenWidthDp, c.screenHeightDp); c.orientation = W > H ? Configuration.ORIENTATION_LANDSCAPE : Configuration.ORIENTATION_PORTRAIT; c.touchscreen = Configuration.TOUCHSCREEN_FINGER; c.keyboard = Configuration.KEYBOARD_NOKEYS; c.keyboardHidden = Configuration.KEYBOARDHIDDEN_NO; c.hardKeyboardHidden = Configuration.HARDKEYBOARDHIDDEN_YES; c.navigation = Configuration.NAVIGATION_NONAV; c.navigationHidden = Configuration.NAVIGATIONHIDDEN_YES;
        c.screenLayout = Configuration.SCREENLAYOUT_SIZE_NORMAL | Configuration.SCREENLAYOUT_LONG_YES | Configuration.SCREENLAYOUT_LAYOUTDIR_LTR; c.uiMode = Configuration.UI_MODE_TYPE_NORMAL | Configuration.UI_MODE_NIGHT_NO; c.seq = 1; return c;
    }
    public static void start(String pkg, String apk, int w, int hh) throws Throwable {
        W = w; H = areaH = hh; Main.pkg = pkg; Main.apk = apk; Looper.prepareMainLooper(); h = new Handler(); Packages.load(); android.os.Environment.initForCurrentUser(); DisplayMetrics dm = new DisplayMetrics(); display().getAppMetrics(dm); Resources.getSystem().updateConfiguration(config(), dm); Choreographer.setFrameDelay(16);
        Thread.setDefaultUncaughtExceptionHandler(new Thread.UncaughtExceptionHandler() { public void uncaughtException(Thread t, Throwable e) { crash(e); } });
        thread = new ActivityThread(); ActivityThread.sCurrentActivityThread = thread; thread.mSystemThread = false; ActivityThread.sMainThreadHandler = thread.getHandler(); com.android.internal.os.RuntimeInit.setApplicationObject(thread.mAppThread.asBinder());
        Activities.begin(thread.mAppThread); Looper.loop();
    }
    static void crash(Throwable e) { Throwable c = e; while (c.getCause() != null && c.getCause() != c) c = c.getCause(); Log.e("AndroidRuntime", Log.getStackTraceString(e)); StackTraceElement[] s = c.getStackTrace(); Native.crash(c.toString() + (s.length > 0 ? "\n" + s[0] : "")); }

    /** called by the kernel between two messages: 1 down, 2 move, 3 up, 4 wheel, 5 key, 6 resized, 7 shown or hidden */
    static void event(int type, int x, int y, int code, int ch, int meta) throws RemoteException {
        long now = SystemClock.uptimeMillis();
        switch (type) {
        case 1: down = now; target = Windows.touched(x, y); if (target != null) send(target, now, MotionEvent.ACTION_DOWN, x, y); break;
        case 2: if (target != null) send(target, now, MotionEvent.ACTION_MOVE, x, y); break;
        case 3: if (target != null) { send(target, now, MotionEvent.ACTION_UP, x, y); target = null; } break;
        case 4: { Windows.Win w = Windows.touched(x, y); if (w == null) break; MotionEvent.PointerProperties[] p = { new MotionEvent.PointerProperties() }; p[0].toolType = MotionEvent.TOOL_TYPE_MOUSE; MotionEvent.PointerCoords[] c = { new MotionEvent.PointerCoords() }; c[0].x = x; c[0].y = y; c[0].setAxisValue(MotionEvent.AXIS_VSCROLL, code); MotionEvent e = MotionEvent.obtain(now, now, MotionEvent.ACTION_SCROLL, 1, p, c, 0, 0, 1, 1, 0, 0, InputDevice.SOURCE_MOUSE, 0); e.offsetLocation(-w.frame.left, -w.frame.top); w.root.enqueueInputEvent(e, null, 0, true); break; }
        case 5: Input.key(code, ch, meta); break;
        case 6: if (x != W) { W = x; H = y; } areaH = y; Windows.resized(); break;
        case 7: Activities.visible(x != 0); break; }
    }
    private static void send(Windows.Win w, long now, int act, float x, float y) {
        MotionEvent.PointerProperties[] p = { new MotionEvent.PointerProperties() }; p[0].id = 0; p[0].toolType = MotionEvent.TOOL_TYPE_FINGER; MotionEvent.PointerCoords[] c = { new MotionEvent.PointerCoords() }; c[0].x = x; c[0].y = y; c[0].pressure = 1; c[0].size = 0.05f; c[0].touchMajor = c[0].touchMinor = 12;
        MotionEvent e = MotionEvent.obtain(down, now, act, 1, p, c, 0, 0, 1, 1, 0, 0, InputDevice.SOURCE_TOUCHSCREEN, 0); e.offsetLocation(-w.frame.left, -w.frame.top); if (w.root != null && w.root.mView != null) w.root.enqueueInputEvent(e, null, 0, true);
    }
    private Main() {}
}
