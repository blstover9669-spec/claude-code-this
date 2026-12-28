package java.lang.reflect;
import java.lang.annotation.Annotation;
public class AccessibleObject implements AnnotatedElement {
    boolean flag;
    protected AccessibleObject() {}
    public boolean isAccessible() { return flag; }
    public void setAccessible(boolean f) { flag = f; }
    public static void setAccessible(AccessibleObject[] o, boolean f) { for (AccessibleObject a : o) a.flag = f; }
    public Annotation[] getDeclaredAnnotations() { return new Annotation[0]; }
    public Annotation[] getAnnotations() { return getDeclaredAnnotations(); }
    @SuppressWarnings("unchecked") public <T extends Annotation> T getAnnotation(Class<T> t) { for (Annotation a : getDeclaredAnnotations()) if (a.annotationType() == t) return (T) a; return null; }
    public boolean isAnnotationPresent(Class<? extends Annotation> t) { return getAnnotation(t) != null; }
}
