package libcore.reflect;
import java.lang.annotation.Annotation;
import java.lang.reflect.Method;
import java.util.ArrayList;
/** Builds annotation objects from what the virtual machine reads out of the DEX file. */
public final class VmAnnotations {
    /** one entry per annotation: { Class type, String name, Object value, name, value ... } */
    private static native Object[][] read(Class<?> c, int kind, int index, int param);
    @SuppressWarnings("unchecked") private static Annotation make(Object[] d) {
        Class<? extends Annotation> t = (Class<? extends Annotation>) d[0]; if (t == null) return null; ArrayList<AnnotationMember> m = new ArrayList<AnnotationMember>();
        for (int i = 1; i + 1 < d.length; i += 2) { Method g; try { g = t.getDeclaredMethod((String) d[i]); } catch (NoSuchMethodException e) { continue; } m.add(new AnnotationMember((String) d[i], fit(d[i + 1], g.getReturnType()), g.getReturnType(), g)); }
        return AnnotationFactory.createAnnotation(t, m.toArray(new AnnotationMember[m.size()]));
    }
    static Object fit(Object v, Class<?> t) {
        if (v instanceof Object[][]) v = make(((Object[][]) v)[0]);
        if (!t.isArray() || !(v instanceof Object[])) return v; Object[] a = (Object[]) v; Class<?> c = t.getComponentType(); Object r = java.lang.reflect.Array.newInstance(c, a.length);
        for (int i = 0; i < a.length; i++) java.lang.reflect.Array.set(r, i, fit(a[i], c)); return r;
    }
    public static Annotation[] of(Class<?> c, int kind, int index) { ArrayList<Annotation> r = new ArrayList<Annotation>(); Object[][] d = read(c, kind, index, -1); if (d != null) for (Object[] x : d) { Annotation a = make(x); if (a != null) r.add(a); } return r.toArray(new Annotation[r.size()]); }
    public static Annotation[][] params(Class<?> c, int index, int n) { Annotation[][] r = new Annotation[n][]; for (int i = 0; i < n; i++) { ArrayList<Annotation> l = new ArrayList<Annotation>(); Object[][] d = read(c, 3, index, i); if (d != null) for (Object[] x : d) { Annotation a = make(x); if (a != null) l.add(a); } r[i] = l.toArray(new Annotation[l.size()]); } return r; }
    public static Object defaultValue(Object raw, Class<?> t) { return fit(raw, t); }
}
