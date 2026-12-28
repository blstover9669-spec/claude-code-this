package sansas.app;
import android.os.*; import android.view.*; import android.view.inputmethod.*; import com.android.internal.view.*; import java.util.*;
/** The input method manager: the phone's own keyboard types into the focused text field. */
final class Input extends Services.Svc {
    private static IInputContext target; private static EditorInfo editor; private static InputDevice dev; private static int seq;
    private final IInputMethodSession session = Services.make(IInputMethodSession.class, new Services.Svc() { Object call(String m, Object[] a) { return Services.NONE; } });
    static synchronized InputDevice device() { if (dev == null) dev = new InputDevice(-1, 1, 0, "Virtual", 0, 0, "virtual", false, 0x101, 2, new KeyCharacterMap(1), false, false, false); return dev; }
    private InputBindResult bind(EditorInfo e, IInputContext c) { editor = e; target = e != null && c != null ? c : null; if (target == null) Native.keyboard(false); return new InputBindResult(session, null, "sansas/keyboard", ++seq, 1); }
    Object call(String m, Object[] a) throws RemoteException {
        switch (m) {
        case "startInput": ((IInputMethodClient) a[0]).setActive(true); return bind((EditorInfo) a[2], (IInputContext) a[1]);
        case "windowGainedFocus": { ((IInputMethodClient) a[0]).setActive(true); InputBindResult r = bind((EditorInfo) a[5], (IInputContext) a[6]); int st = (Integer) a[3] & 15; if (target != null && (st == 4 || st == 5)) Native.keyboard(true); return r; }
        case "showSoftInput": if (a[2] != null) ((ResultReceiver) a[2]).send(InputMethodManager.RESULT_SHOWN, null); Native.keyboard(true); return true;
        case "hideSoftInput": if (a[2] != null) ((ResultReceiver) a[2]).send(InputMethodManager.RESULT_HIDDEN, null); Native.keyboard(false); return true;
        case "getInputMethodList": case "getEnabledInputMethodList": return new ArrayList<InputMethodInfo>(); } return Services.NONE;
    }
    /** a key from the phone: characters go into the text field, everything else becomes a key event */
    static void key(int code, int ch, int meta) throws RemoteException {
        if (target != null && ch >= 32) { target.commitText(new String(Character.toChars(ch)), 1); return; }
        if (target != null && code == KeyEvent.KEYCODE_ENTER && editor != null) { int act = editor.imeOptions & EditorInfo.IME_MASK_ACTION; if ((editor.inputType & android.text.InputType.TYPE_TEXT_FLAG_MULTI_LINE) == 0 && (editor.imeOptions & EditorInfo.IME_FLAG_NO_ENTER_ACTION) == 0 && act != EditorInfo.IME_ACTION_NONE && act != 0) { target.performEditorAction(act); return; } }
        if (code == 0 && ch > 0) { KeyEvent[] e = KeyCharacterMap.load(-1).getEvents(new char[] { (char) ch }); if (e != null) for (KeyEvent k : e) Windows.key(k); return; }
        long t = SystemClock.uptimeMillis(); for (int act = 0; act < 2; act++) Windows.key(new KeyEvent(t, t, act, code, 0, meta, -1, 0, KeyEvent.FLAG_FROM_SYSTEM | KeyEvent.FLAG_VIRTUAL_HARD_KEY, InputDevice.SOURCE_KEYBOARD));
    }
}
