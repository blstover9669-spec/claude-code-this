package sansas.app;
import android.app.*; import android.content.*; import android.content.pm.*; import android.database.*; import android.net.*; import android.os.*; import android.view.*; import android.view.inputmethod.*;
import com.android.internal.view.*; import java.lang.reflect.*; import java.util.*;

/** The system services. Android's own classes call them through their usual interfaces; anything not listed here answers with "nothing". */
public final class Services {
    static final Object NONE = new Object(); private static final HashMap<String, IBinder> hosts = new HashMap<String, IBinder>();
    public static synchronized IBinder binder(String name) { IBinder b = hosts.get(name); if (b == null) hosts.put(name, b = new Host()); return b; }

    static final class Host extends Binder {
        private final HashMap<String, IInterface> made = new HashMap<String, IInterface>();
        @Override public synchronized IInterface queryLocalInterface(String d) {
            IInterface i = made.get(d); if (i != null) return i;
            try { i = (IInterface) make(Class.forName(d.indexOf('.') < 0 ? "android.os.storage." + d : d), service(d), this); } catch (ClassNotFoundException e) { return null; }
            made.put(d, i); return i;
        }
    }
    abstract static class Svc implements InvocationHandler {
        IBinder binder;
        abstract Object call(String m, Object[] a) throws Throwable;
        public final Object invoke(Object p, Method m, Object[] a) throws Throwable {
            String n = m.getName(); if (n.equals("asBinder")) return binder; if (m.getDeclaringClass() == Object.class) return n.equals("equals") ? (Object) (p == a[0]) : n.equals("hashCode") ? (Object) System.identityHashCode(p) : getClass().getName();
            Object r = call(n, a); return r == NONE ? zero(m.getReturnType()) : r;
        }
    }
    static Object make(Class<?> c, Svc s, IBinder b) { s.binder = b; return java.lang.reflect.Proxy.newProxyInstance(Services.class.getClassLoader(), new Class<?>[] { c }, s); }
    @SuppressWarnings("unchecked") static <T> T make(Class<T> c, Svc s) { return (T) make(c, s, new Binder()); }
    private static Object zero(Class<?> c) {
        if (!c.isPrimitive()) { if (List.class.isAssignableFrom(c)) return new ArrayList<Object>(); if (c == Map.class) return new HashMap<Object, Object>(); if (c == ParceledListSlice.class) return new ParceledListSlice<Parcelable>(new ArrayList<Parcelable>()); if (c.isArray()) return java.lang.reflect.Array.newInstance(c.getComponentType(), 0); return null; }
        if (c == boolean.class) return false; if (c == int.class) return 0; if (c == long.class) return 0L; if (c == float.class) return 0f; if (c == double.class) return 0.0; return null;
    }
    private static final Svc nothing() { return new Svc() { Object call(String m, Object[] a) { return NONE; } }; }

    private static Svc service(String d) {
        switch (d) {
        case "android.app.IActivityManager": return Activities.I;
        case "android.content.pm.IPackageManager": return Packages.I;
        case "android.view.IWindowManager": return Windows.MANAGER;
        case "com.android.internal.view.IInputMethodManager": return new Input();
        case "android.hardware.display.IDisplayManager": return new Svc() { Object call(String m, Object[] a) { return m.equals("getDisplayIds") ? new int[] { 0 } : m.equals("getDisplayInfo") ? (Object) Main.display() : NONE; } };
        case "android.hardware.input.IInputManager": return new Svc() { Object call(String m, Object[] a) { return m.equals("getInputDevice") ? (Object) Input.device() : m.equals("getInputDeviceIds") ? new int[] { -1 } : NONE; } };
        case "android.app.INotificationManager": return new Notes();
        case "android.content.IClipboard": return new Clip();
        case "android.content.IContentService": return new Observers();
        case "android.app.IAlarmManager": return new Alarms();
        case "android.net.IConnectivityManager": return new Net();
        case "android.os.IPowerManager": return new Svc() { Object call(String m, Object[] a) { return m.equals("isInteractive") || m.equals("isWakeLockLevelSupported") || m.equals("isScreenOn") ? (Object) true : NONE; } };
        case "android.os.IUserManager": return new Svc() { Object call(String m, Object[] a) { return m.equals("getUserInfo") || m.equals("getProfileParent") ? (Object) new UserInfo(0, "Owner", UserInfo.FLAG_PRIMARY) : m.equals("getApplicationRestrictions") || m.equals("getUserRestrictions") ? (Object) new Bundle() : m.equals("getProfiles") ? (Object) new ArrayList<UserInfo>(Collections.singletonList(new UserInfo(0, "Owner", UserInfo.FLAG_PRIMARY))) : NONE; } };
        case "android.os.storage.IMountService": case "IMountService": return new Svc() { Object call(String m, Object[] a) { return m.equals("getVolumeList") ? (Object) new android.os.storage.StorageVolume[] { new android.os.storage.StorageVolume("emulated", 1, new java.io.File("/storage/emulated/0"), "Internal storage", true, false, true, 0L, false, 0L, new UserHandle(0), null, "mounted") } : m.equals("getVolumeState") ? (Object) "mounted" : m.equals("isExternalStorageEmulated") ? (Object) true : NONE; } };
        case "android.media.IAudioService": return new Svc() { Object call(String m, Object[] a) { return m.equals("getStreamMaxVolume") || m.equals("getLastAudibleStreamVolume") ? (Object) 15 : m.equals("getStreamVolume") ? (Object) Native.volume(-1) : m.equals("setStreamVolume") ? (Object) Native.volume((Integer) a[1]) : m.equals("adjustSuggestedStreamVolume") || m.equals("adjustStreamVolume") ? (Object) Native.volume(Math.max(0, Math.min(15, Native.volume(-1) + (Integer) a[m.length() == 18 ? 1 : 0]))) : m.equals("getRingerModeExternal") || m.equals("getRingerModeInternal") ? (Object) 2 : m.equals("requestAudioFocus") || m.equals("abandonAudioFocus") ? (Object) 1 : NONE; } };
        case "com.android.internal.app.IAppOpsService": return nothing();
        default: return nothing();
        }
    }

    /* ---- clipboard, shared by the windows of this app ---- */
    static final class Clip extends Svc {
        private ClipData d; private final ArrayList<IOnPrimaryClipChangedListener> l = new ArrayList<IOnPrimaryClipChangedListener>();
        Object call(String m, Object[] a) throws RemoteException {
            switch (m) {
            case "setPrimaryClip": d = (ClipData) a[0]; for (IOnPrimaryClipChangedListener x : new ArrayList<IOnPrimaryClipChangedListener>(l)) x.dispatchPrimaryClipChanged(); return null;
            case "getPrimaryClip": return d; case "getPrimaryClipDescription": return d == null ? null : d.getDescription(); case "hasPrimaryClip": return d != null; case "hasClipboardText": return d != null && d.getItemAt(0).getText() != null && d.getItemAt(0).getText().length() > 0;
            case "addPrimaryClipChangedListener": l.add((IOnPrimaryClipChangedListener) a[0]); return null; case "removePrimaryClipChangedListener": l.remove(a[0]); return null; } return NONE;
        }
    }
    /* ---- toasts and notifications ---- */
    static final class Notes extends Svc {
        private ITransientNotification cur;
        Object call(String m, final Object[] a) throws RemoteException {
            switch (m) {
            case "enqueueToast": { final ITransientNotification t = (ITransientNotification) a[1]; if (cur != null) cur.hide(); cur = t; t.show(); Main.h.postDelayed(new Runnable() { public void run() { if (cur == t) try { cur = null; t.hide(); } catch (RemoteException e) { } } }, (Integer) a[2] == 0 ? 2000 : 3500); return null; }
            case "cancelToast": if (cur == a[1]) cur = null; ((ITransientNotification) a[1]).hide(); return null;
            case "enqueueNotificationWithTag": { Notification n = (Notification) a[4]; CharSequence s = n.extras == null ? null : n.extras.getCharSequence(Notification.EXTRA_TITLE); if (s != null && (n.flags & Notification.FLAG_FOREGROUND_SERVICE) == 0) Native.message(s.toString()); return null; } } return NONE;
        }
    }
    /* ---- content observers ---- */
    static final class Observers extends Svc {
        private static final class O { Uri u; boolean d; IContentObserver o; } private final ArrayList<O> l = new ArrayList<O>();
        synchronized Object call(String m, Object[] a) throws RemoteException {
            if (m.equals("registerContentObserver")) { O o = new O(); o.u = (Uri) a[0]; o.d = (Boolean) a[1]; o.o = (IContentObserver) a[2]; l.add(o); return null; }
            if (m.equals("unregisterContentObserver")) { for (Iterator<O> i = l.iterator(); i.hasNext();) if (i.next().o.asBinder() == ((IContentObserver) a[0]).asBinder()) i.remove(); return null; }
            if (m.equals("notifyChange")) { Uri u = (Uri) a[0]; IContentObserver self = (IContentObserver) a[1]; for (O o : new ArrayList<O>(l)) { String p = o.u.toString(), q = u.toString(); if (!p.equals(q) && !(q.startsWith(p) && (o.d || p.length() == 0)) && !p.startsWith(q)) continue; boolean me = self != null && self.asBinder() == o.o.asBinder(); if (!me || (Boolean) a[2]) o.o.onChange(me, u, 0); } return null; }
            return m.equals("getMasterSyncAutomatically") ? (Object) false : NONE;
        }
    }
    /* ---- alarms: only while the app runs ---- */
    static final class Alarms extends Svc {
        private static final class A implements Runnable { PendingIntent op; long every; public void run() { try { op.send(); } catch (PendingIntent.CanceledException e) { return; } if (every > 0) Main.h.postDelayed(this, every); } } private final ArrayList<A> l = new ArrayList<A>();
        synchronized Object call(String m, Object[] a) {
            if (m.equals("remove")) { drop((PendingIntent) a[0]); return null; } if (!m.equals("set")) return NONE; A x = new A(); int type = -1; long at = 0; int k = 0;
            for (Object o : a) { if (o instanceof PendingIntent) x.op = (PendingIntent) o; else if (o instanceof Integer && type < 0) type = (Integer) o; else if (o instanceof Long) { if (k == 0) at = (Long) o; else if (k == 2) x.every = (Long) o; k++; } } if (x.op == null) return null; drop(x.op); l.add(x); long now = type < 2 ? System.currentTimeMillis() : SystemClock.elapsedRealtime(); Main.h.postDelayed(x, Math.max(0, at - now)); return null;
        }
        private void drop(PendingIntent p) { for (Iterator<A> i = l.iterator(); i.hasNext();) { A x = i.next(); if (x.op.equals(p)) { Main.h.removeCallbacks(x); i.remove(); } } }
    }
    /* ---- network state ---- */
    static final class Net extends Svc {
        private static NetworkInfo info() { boolean on = Native.online() == 2; NetworkInfo n = new NetworkInfo(ConnectivityManager.TYPE_ETHERNET, 0, "ETHERNET", ""); n.setIsAvailable(on); n.setDetailedState(on ? NetworkInfo.DetailedState.CONNECTED : NetworkInfo.DetailedState.DISCONNECTED, null, null); return n; }
        Object call(String m, Object[] a) { switch (m) { case "getActiveNetworkInfo": case "getActiveNetworkInfoForUid": return Native.online() == 2 ? info() : null; case "getNetworkInfo": { int t = (Integer) a[0]; if (t == ConnectivityManager.TYPE_ETHERNET) return info(); NetworkInfo n = new NetworkInfo(t, 0, t == 1 ? "WIFI" : "MOBILE", ""); n.setDetailedState(NetworkInfo.DetailedState.DISCONNECTED, null, null); return n; } case "getAllNetworkInfo": return new NetworkInfo[] { info() }; case "isNetworkSupported": return ((Integer) a[0]) == ConnectivityManager.TYPE_ETHERNET; case "isActiveNetworkMetered": return false; } return NONE; }
    }
    /* ---- settings, answered from a small table ---- */
    static IActivityManager.ContentProviderHolder settings(String authority) {
        ProviderInfo p = new ProviderInfo(); p.authority = authority; p.name = "settings"; p.packageName = "android"; p.applicationInfo = new ApplicationInfo(); p.applicationInfo.packageName = "android"; p.applicationInfo.uid = 1000; p.exported = true;
        IActivityManager.ContentProviderHolder h = new IActivityManager.ContentProviderHolder(p); h.noReleaseNeeded = true;
        h.provider = make(IContentProvider.class, new Svc() { final HashMap<String, String> set = new HashMap<String, String>();
            Object call(String m, Object[] a) {
                if (m.equals("query")) return new MatrixCursor(a[2] == null ? new String[] { "_id" } : (String[]) a[2]); if (!m.equals("call")) return NONE; String op = (String) a[1], k = (String) a[2]; if (op.startsWith("PUT")) { set.put(k, ((Bundle) a[3]).getString("value")); return null; }
                String v = set.containsKey(k) ? set.get(k) : k.equals("android_id") ? "5a4e5a5305000001" : k.endsWith("_animation_scale") || k.equals("animator_duration_scale") || k.equals("font_scale") ? "1" : k.equals("time_12_24") ? "24" : k.equals("screen_brightness") ? "255" : k.equals("screen_off_timeout") ? "600000" : k.equals("install_non_market_apps") || k.equals("device_provisioned") || k.equals("user_setup_complete") ? "1" : k.equals("show_password") ? "1" : k.equals("long_press_timeout") ? "500" : null; Bundle b = new Bundle(); b.putString("value", v); return b;
            } }); return h;
    }
    private Services() {}
}
