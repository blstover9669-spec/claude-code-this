package java.lang.reflect;
import java.io.Serializable;
import java.util.Arrays;
import java.util.HashMap;
public class Proxy implements Serializable {
    protected InvocationHandler h;
    private static final HashMap<Object, Class<?>> made = new HashMap<Object, Class<?>>(); private static int next;
    protected Proxy(InvocationHandler h) { this.h = h; }
    public static Class<?> getProxyClass(ClassLoader l, Class<?>... i) { synchronized (made) { Object k = Arrays.asList(i.clone()); Class<?> c = made.get(k); if (c == null) { c = generate("$Proxy" + next++, i); made.put(k, c); } return c; } }
    public static Object newProxyInstance(ClassLoader l, Class<?>[] i, InvocationHandler h) { if (h == null) throw new NullPointerException("h == null"); Proxy p = (Proxy) alloc(getProxyClass(l, i)); p.h = h; return p; }
    public static boolean isProxyClass(Class<?> c) { return Proxy.class.isAssignableFrom(c) && c != Proxy.class; }
    public static InvocationHandler getInvocationHandler(Object p) { if (!(p instanceof Proxy)) throw new IllegalArgumentException("not a proxy instance"); return ((Proxy) p).h; }
    private static native Class<?> generate(String name, Class<?>[] i); private static native Object alloc(Class<?> c);
}
