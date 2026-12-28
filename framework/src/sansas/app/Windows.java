package sansas.app;
import android.content.res.Configuration; import android.graphics.*; import android.os.*; import android.view.*; import java.util.*;
/** The window manager: places windows, gives them surfaces and decides who gets touches and keys. */
final class Windows {
    static final class Win { IWindow client; ViewRootImpl root; int id; WindowManager.LayoutParams a; final Rect frame = new Rect(); boolean shown, media, first = true, sub; Win parent; int rw, rh; long surface; }
    private static final ArrayList<Win> list = new ArrayList<Win>(); private static Win focus;
    private static final int NOT_FOCUSABLE = 8, NOT_TOUCHABLE = 16, NOT_TOUCH_MODAL = 32, IN_SCREEN = 0x100, NO_LIMITS = 0x200, WATCH_OUTSIDE = 0x40000, DIM = 2;
    static Win of(IWindow w) { IBinder b = w.asBinder(); for (Win x : list) if (x.client.asBinder() == b) return x; return null; }

    private static int add(IWindow w, WindowManager.LayoutParams a, boolean input) {
        Win x = new Win(); x.client = w; x.a = new WindowManager.LayoutParams(); x.a.copyFrom(a); if (w instanceof ViewRootImpl.W) x.root = ((ViewRootImpl.W) w).mViewAncestor.get(); x.media = a.type == 1001 || a.type == 1004; x.sub = a.type >= 1000 && a.type < 2000;
        if (x.sub) for (Win p : list) if (p.client.asBinder() == a.token) x.parent = p; x.id = Native.winAdd(a.type, x.parent == null ? 0 : x.parent.id, x.media); int i = list.size(); if (x.media && x.parent != null) i = list.indexOf(x.parent); else if (a.type < 2000) while (i > 0 && list.get(i - 1).a.type >= 2000) i--; list.add(i, x); return 3;
    }
    private static int size(int want, int asked, int room) { return want == ViewGroup.LayoutParams.MATCH_PARENT ? room : asked; }
    private static void place(Win x, Rect out) {
        Rect scr = new Rect(0, 0, Main.W, (x.a.softInputMode & 0xF0) == 0x30 ? Main.H : Main.areaH), box = x.parent != null && ((x.a.flags & IN_SCREEN) == 0 || x.media) ? x.parent.frame : scr; int w = size(x.a.width, x.rw, box.width()), hh = size(x.a.height, x.rh, box.height()); int g = x.a.gravity == 0 && x.media ? Gravity.LEFT | Gravity.TOP : x.a.gravity;
        if ((x.a.flags & NO_LIMITS) == 0 && !x.media) { w = Math.min(w, scr.width()); hh = Math.min(hh, scr.height()); } Gravity.apply(g, w, hh, box, (int) (x.a.x + x.a.horizontalMargin * box.width()), (int) (x.a.y + x.a.verticalMargin * box.height()), out); if ((x.a.flags & NO_LIMITS) == 0 && !x.media) Gravity.applyDisplay(g, scr, out);
    }
    private static int relayout(IWindow w, WindowManager.LayoutParams a, int rw, int rh, int vis, Rect frame, Rect over, Rect content, Rect visible, Rect stable, Rect outsets, Configuration cfg, Surface s) throws RemoteException {
        Win x = of(w); if (x == null) return 0; if (a != null) x.a.copyFrom(a); x.rw = rw; x.rh = rh; boolean show = vis == View.VISIBLE; place(x, x.frame); int r = 1; if (x.first) { r |= 2; x.first = false; }
        boolean opaque = !x.media && x.a.format == PixelFormat.OPAQUE; boolean fresh = Native.winPlace(x.id, x.frame.left - x.a.surfaceInsets.left, x.frame.top - x.a.surfaceInsets.top, x.frame.width() + x.a.surfaceInsets.left + x.a.surfaceInsets.right, x.frame.height() + x.a.surfaceInsets.top + x.a.surfaceInsets.bottom, show, opaque || x.media && x.a.format != PixelFormat.TRANSLUCENT && x.a.format != PixelFormat.TRANSPARENT, x.a.alpha, (x.a.flags & DIM) != 0 ? x.a.dimAmount : 0);
        if (show) { long p = Native.winSurface(x.id); synchronized (s.mLock) { if (s.mNativeObject != p) { s.setNativeObjectLocked(p); r |= 4; } else if (fresh) { s.mGenerationId++; r |= 4; } } } else if (s.isValid()) s.release();
        frame.set(x.frame); over.setEmpty(); content.setEmpty(); visible.setEmpty(); stable.setEmpty(); outsets.setEmpty(); cfg.setTo(Main.config()); if (x.root != null && x.a.type < 1000 && show) Native.lightBars((x.root.mView != null) && (x.root.mView.getSystemUiVisibility() & View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR) != 0); if (show != x.shown) { x.shown = show; refocus(); } return r;
    }
    private static void remove(IWindow w) throws RemoteException { Win x = of(w); if (x == null) return; list.remove(x); Native.winRemove(x.id); if (focus == x) focus = null; refocus(); }
    private static void refocus() throws RemoteException {
        Win n = null; for (int i = list.size() - 1; i >= 0 && n == null; i--) { Win x = list.get(i); if (x.shown && !x.media && x.root != null && (x.a.flags & NOT_FOCUSABLE) == 0 && x.a.type != WindowManager.LayoutParams.TYPE_TOAST) n = x; }
        if (n == focus) return; Win o = focus; focus = n; if (o != null) o.client.windowFocusChanged(false, true); if (n != null) n.client.windowFocusChanged(true, true); else Native.keyboard(false);
    }
    static Win touched(int px, int py) {
        for (int i = list.size() - 1; i >= 0; i--) {
            Win x = list.get(i); if (!x.shown || x.media || x.root == null || (x.a.flags & NOT_TOUCHABLE) != 0) continue; if (x.frame.contains(px, py) || (x.a.flags & (NOT_FOCUSABLE | NOT_TOUCH_MODAL)) == 0) return x;
            if ((x.a.flags & WATCH_OUTSIDE) != 0) { long t = SystemClock.uptimeMillis(); MotionEvent e = MotionEvent.obtain(t, t, MotionEvent.ACTION_OUTSIDE, px - x.frame.left, py - x.frame.top, 0); e.setSource(InputDevice.SOURCE_TOUCHSCREEN); x.root.enqueueInputEvent(e, null, 0, true); }
        } return null;
    }
    static void key(KeyEvent e) { if (focus != null && focus.root != null) focus.root.enqueueInputEvent(e, null, 0, true); else if (e.getKeyCode() == KeyEvent.KEYCODE_BACK && e.getAction() == KeyEvent.ACTION_UP) Activities.back(); }
    static void resized() throws RemoteException { Rect z = new Rect(); for (Win x : new ArrayList<Win>(list)) if (!x.media && x.shown) { Rect f = new Rect(); place(x, f); x.client.resized(f, z, z, z, z, z, true, null); } }

    static final Services.Svc MANAGER = new Services.Svc() { Object call(String m, Object[] a) throws RemoteException {
        switch (m) { case "openSession": return Services.make(IWindowSession.class, SESSION); case "getAnimationScale": case "getCurrentAnimatorScale": return 1f; case "getAnimationScales": return new float[] { 1, 1, 1 };
        case "getInitialDisplaySize": case "getBaseDisplaySize": ((Point) a[1]).set(Main.W, Main.H); return null; case "getInitialDisplayDensity": case "getBaseDisplayDensity": return Main.DPI; } return Services.NONE;
    } };
    private static final Services.Svc SESSION = new Services.Svc() { Object call(String m, Object[] a) throws RemoteException {
        synchronized (Windows.class) { switch (m) {
        case "addToDisplay": ((Rect) a[5]).setEmpty(); ((Rect) a[6]).setEmpty(); ((Rect) a[7]).setEmpty(); return add((IWindow) a[0], (WindowManager.LayoutParams) a[2], true); case "add": return add((IWindow) a[0], (WindowManager.LayoutParams) a[2], true); case "addToDisplayWithoutInputChannel": case "addWithoutInputChannel": return add((IWindow) a[0], (WindowManager.LayoutParams) a[2], false);
        case "relayout": return relayout((IWindow) a[0], (WindowManager.LayoutParams) a[2], (Integer) a[3], (Integer) a[4], (Integer) a[5], (Rect) a[7], (Rect) a[8], (Rect) a[9], (Rect) a[10], (Rect) a[11], (Rect) a[12], (Configuration) a[13], (Surface) a[14]);
        case "remove": remove((IWindow) a[0]); return null; case "getDisplayFrame": ((Rect) a[1]).set(0, 0, Main.W, Main.H); return null; case "getInTouchMode": return true; } } return Services.NONE;
    } };
    private Windows() {}
}
