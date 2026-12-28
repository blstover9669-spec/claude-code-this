package java.lang;
import java.io.InputStream;
import java.io.Serializable;
import java.lang.annotation.Annotation;
import java.lang.annotation.Inherited;
import java.lang.reflect.*;
import java.net.URL;
import java.security.ProtectionDomain;
import java.util.ArrayList;
import java.util.HashSet;
import libcore.reflect.*;
import libcore.util.EmptyArray;

/** SansasOS version: the class data lives in the virtual machine; only small caches are fields (at most six words). */
public final class Class<T> implements Serializable, AnnotatedElement, GenericDeclaration, Type {
    private static final long serialVersionUID = 3206093459760846163L;
    private String name;
    private Object constants;
    private Class() {}

    public static Class<?> forName(String n) throws ClassNotFoundException { return forName(n, true, null); }
    public static Class<?> forName(String n, boolean init, ClassLoader l) throws ClassNotFoundException {
        if (n == null) throw new NullPointerException("className == null");
        Class<?> c = find(n, init);
        if (c == null) throw new ClassNotFoundException(n);
        return c;
    }
    static native Class<?> find(String name, boolean init);
    private native String getName0();
    public String getName() { String s = name; if (s == null) name = s = getName0(); return s; }
    public String getSimpleName() {
        if (isArray()) return getComponentType().getSimpleName() + "[]";
        if (isAnonymousClass()) return "";
        if (isMemberClass() || isLocalClass()) { String i = innerName(); if (i != null) return i; }
        String n = getName(); int d = n.lastIndexOf('.'); return d > 0 ? n.substring(d + 1) : n;
    }
    public String getCanonicalName() {
        if (isLocalClass() || isAnonymousClass()) return null;
        if (isArray()) { String n = getComponentType().getCanonicalName(); return n == null ? null : n + "[]"; }
        if (isMemberClass()) { String n = getDeclaringClass().getCanonicalName(); return n == null ? null : n + "." + getSimpleName(); }
        return getName();
    }
    private native String innerName();                    // from the InnerClass annotation
    private native boolean isInner();
    public native Class<?> getDeclaringClass();
    public native Class<?> getEnclosingClass();
    private native Object enclosingMember();
    public Method getEnclosingMethod() { Object m = enclosingMember(); return m instanceof Method ? (Method) m : null; }
    public Constructor<?> getEnclosingConstructor() { Object m = enclosingMember(); return m instanceof Constructor ? (Constructor<?>) m : null; }
    public boolean isAnonymousClass() { return isInner() && innerName() == null; }
    public boolean isLocalClass() { return isInner() && innerName() != null && getDeclaringClass() == null; }
    public boolean isMemberClass() { return getDeclaringClass() != null; }
    public native Class<?>[] getDeclaredClasses();
    public Class<?>[] getClasses() { ArrayList<Class<?>> r = new ArrayList<Class<?>>(); for (Class<?> c = this; c != null; c = c.getSuperclass()) for (Class<?> k : c.getDeclaredClasses()) if (Modifier.isPublic(k.getModifiers())) r.add(k); return r.toArray(new Class<?>[r.size()]); }

    public native Class<? super T> getSuperclass();
    public native Class<?>[] getInterfaces();
    public native Class<?> getComponentType();
    private native int getFlags();
    public int getModifiers() { return getFlags() & 0xFFFF & ~0x20; }
    public int getAccessFlags() { return getFlags(); }
    public boolean isInterface() { return (getFlags() & 0x200) != 0; }
    public boolean isAnnotation() { return (getFlags() & 0x2000) != 0; }
    public boolean isSynthetic() { return (getFlags() & 0x1000) != 0; }
    public boolean isEnum() { return (getFlags() & 0x4000) != 0 && getSuperclass() == Enum.class; }
    public boolean isArray() { return getComponentType() != null; }
    public native boolean isPrimitive();
    public boolean isFinalizable() { return false; }
    public native boolean isInstance(Object o);
    public native boolean isAssignableFrom(Class<?> c);
    @SuppressWarnings("unchecked") public T cast(Object o) { if (o == null || isInstance(o)) return (T) o; throw new ClassCastException(o.getClass().getName() + " cannot be cast to " + getName()); }
    @SuppressWarnings("unchecked") public <U> Class<? extends U> asSubclass(Class<U> c) { if (c.isAssignableFrom(this)) return (Class<? extends U>) this; throw new ClassCastException(getName() + " cannot be cast to " + c.getName()); }
    public native T newInstance() throws InstantiationException, IllegalAccessException;
    public ClassLoader getClassLoader() { return isPrimitive() ? null : getClassLoaderImpl(); }
    ClassLoader getClassLoaderImpl() { return fromApp() ? ClassLoader.getSystemClassLoader() : null; }
    private native boolean fromApp();
    public Package getPackage() { ClassLoader l = getClassLoaderImpl(); if (l == null) l = ClassLoader.getSystemClassLoader(); String n = getName(); int d = n.lastIndexOf('.'); return d < 0 ? null : l.packageFor(n.substring(0, d)); }
    public ProtectionDomain getProtectionDomain() { return null; }
    public Object[] getSigners() { return null; }
    public boolean desiredAssertionStatus() { return false; }
    public URL getResource(String n) { return ClassLoader.getSystemClassLoader().getResource(resolve(n)); }
    public InputStream getResourceAsStream(String n) { return ClassLoader.getSystemClassLoader().getResourceAsStream(resolve(n)); }
    private String resolve(String n) { if (n.startsWith("/")) return n.substring(1); String p = getName(); int d = p.lastIndexOf('.'); return d < 0 ? n : p.substring(0, d).replace('.', '/') + "/" + n; }
    @SuppressWarnings("unchecked") public T[] getEnumConstants() { return isEnum() ? (T[]) Enum.getSharedConstants((Class) this).clone() : null; }

    // ---- members ----
    private native Object[] members(int kind);            // 0 methods, 1 constructors, 2 fields
    public Method[] getDeclaredMethods() { return (Method[]) members(0); }
    public Method[] getDeclaredMethodsUnchecked(boolean pub) { return getDeclaredMethods(); }
    @SuppressWarnings("unchecked") public Constructor<?>[] getDeclaredConstructors() { return (Constructor<?>[]) members(1); }
    public Field[] getDeclaredFields() { return (Field[]) members(2); }
    public Field[] getDeclaredFieldsUnchecked(boolean pub) { return getDeclaredFields(); }
    public Constructor<?>[] getConstructors() { ArrayList<Constructor<?>> r = new ArrayList<Constructor<?>>(); for (Constructor<?> c : getDeclaredConstructors()) if (Modifier.isPublic(c.getModifiers())) r.add(c); return r.toArray(new Constructor<?>[r.size()]); }
    public Method[] getMethods() {
        ArrayList<Method> r = new ArrayList<Method>(); collect(r, this, new HashSet<String>()); return r.toArray(new Method[r.size()]);
    }
    private static void collect(ArrayList<Method> r, Class<?> c, HashSet<String> seen) {
        for (Class<?> k = c; k != null; k = k.getSuperclass()) for (Method m : k.getDeclaredMethods()) if (Modifier.isPublic(m.getModifiers()) && seen.add(m.key())) r.add(m);
        for (Class<?> k = c; k != null; k = k.getSuperclass()) for (Class<?> i : k.getInterfaces()) collect(r, i, seen);
    }
    public Field[] getFields() { ArrayList<Field> r = new ArrayList<Field>(); for (Class<?> k = this; k != null; k = k.getSuperclass()) { for (Field f : k.getDeclaredFields()) if (Modifier.isPublic(f.getModifiers())) r.add(f); for (Class<?> i : k.getInterfaces()) for (Field f : i.getFields()) r.add(f); } return r.toArray(new Field[r.size()]); }
    private static boolean same(Class<?>[] a, Class<?>[] b) { if (b == null) b = EmptyArray.CLASS; if (a.length != b.length) return false; for (int i = 0; i < a.length; i++) if (a[i] != b[i]) return false; return true; }
    private native Method findMethod(String n, Class<?>[] args);        // this class only
    public Method getDeclaredMethod(String n, Class<?>... args) throws NoSuchMethodException { if (n == null) throw new NullPointerException("name == null"); Method m = findMethod(n, args); if (m == null) throw new NoSuchMethodException(describe(n, args)); return m; }
    public Method getMethod(String n, Class<?>... args) throws NoSuchMethodException { if (n == null) throw new NullPointerException("name == null"); Method m = lookup(this, n, args); if (m == null) throw new NoSuchMethodException(describe(n, args)); return m; }
    private static Method lookup(Class<?> c, String n, Class<?>[] args) {
        for (Class<?> k = c; k != null; k = k.getSuperclass()) { Method m = k.findMethod(n, args); if (m != null && Modifier.isPublic(m.getModifiers())) return m; }
        for (Class<?> k = c; k != null; k = k.getSuperclass()) for (Class<?> i : k.getInterfaces()) { Method m = lookup(i, n, args); if (m != null) return m; }
        return null;
    }
    private String describe(String n, Class<?>[] a) { StringBuilder b = new StringBuilder(n).append(" ["); for (int i = 0; a != null && i < a.length; i++) { if (i > 0) b.append(", "); b.append(a[i]); } return b.append("] in ").append(this).toString(); }
    @SuppressWarnings("unchecked") public Constructor<T> getDeclaredConstructor(Class<?>... args) throws NoSuchMethodException { for (Constructor<?> c : getDeclaredConstructors()) if (same(c.getParameterTypes(), args)) return (Constructor<T>) c; throw new NoSuchMethodException(describe("<init>", args)); }
    public Constructor<T> getConstructor(Class<?>... args) throws NoSuchMethodException { Constructor<T> c = getDeclaredConstructor(args); if (!Modifier.isPublic(c.getModifiers())) throw new NoSuchMethodException(describe("<init>", args)); return c; }
    private native Field findField(String n);
    public Field getDeclaredField(String n) throws NoSuchFieldException { if (n == null) throw new NullPointerException("name == null"); Field f = findField(n); if (f == null) throw new NoSuchFieldException(n); return f; }
    public Field getField(String n) throws NoSuchFieldException {
        if (n == null) throw new NullPointerException("name == null");
        for (Class<?> k = this; k != null; k = k.getSuperclass()) { Field f = k.findField(n); if (f != null && Modifier.isPublic(f.getModifiers())) return f; for (Class<?> i : k.getInterfaces()) try { return i.getField(n); } catch (NoSuchFieldException e) { } }
        throw new NoSuchFieldException(n);
    }

    // ---- annotations and generics ----
    public Annotation[] getDeclaredAnnotations() { return VmAnnotations.of(this, 0, 0); }
    public Annotation[] getAnnotations() { ArrayList<Annotation> r = new ArrayList<Annotation>(); for (Annotation a : getDeclaredAnnotations()) r.add(a); for (Class<?> k = getSuperclass(); k != null; k = k.getSuperclass()) for (Annotation a : k.getDeclaredAnnotations()) if (a.annotationType().isAnnotationPresent(Inherited.class)) r.add(a); return r.toArray(new Annotation[r.size()]); }
    @SuppressWarnings("unchecked") public <A extends Annotation> A getAnnotation(Class<A> t) { for (Annotation a : t == Inherited.class ? getDeclaredAnnotations() : getAnnotations()) if (a.annotationType() == t) return (A) a; return null; }
    public boolean isAnnotationPresent(Class<? extends Annotation> t) { return getAnnotation(t) != null; }
    private native String signature();
    private GenericSignatureParser parse() { GenericSignatureParser p = new GenericSignatureParser(ClassLoader.getSystemClassLoader()); p.parseForClass(this, signature()); return p; }
    @SuppressWarnings("unchecked") public TypeVariable<Class<T>>[] getTypeParameters() { return parse().formalTypeParameters.clone(); }
    public Type getGenericSuperclass() { Type t = getSuperclass(); if (t != null && signature() != null) t = parse().superclassType; return Types.getType(t); }
    public Type[] getGenericInterfaces() { return signature() == null ? getInterfaces() : Types.getTypeArray(parse().interfaceTypes, false); }

    @Override public String toString() { return isPrimitive() ? getName() : (isInterface() ? "interface " : "class ") + getName(); }
}
