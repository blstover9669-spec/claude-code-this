package java.lang;
import java.io.*; import java.net.URL; import java.nio.ByteBuffer; import java.security.ProtectionDomain; import java.util.*;
public abstract class ClassLoader {
    private static ClassLoader system; private final ClassLoader parent; private final HashMap<String, Package> pk = new HashMap<String, Package>();
    protected ClassLoader() { this(null, 0); } protected ClassLoader(ClassLoader p) { this(p, 0); } ClassLoader(ClassLoader p, int x) { parent = p; }
    public static synchronized ClassLoader getSystemClassLoader() { if (system == null) system = new dalvik.system.PathClassLoader("", null); return system; }
    public Class<?> loadClass(String n) throws ClassNotFoundException { return loadClass(n, false); }
    protected Class<?> loadClass(String n, boolean r) throws ClassNotFoundException { Class<?> c = findLoadedClass(n); if (c == null && parent != null) try { c = parent.loadClass(n, false); } catch (ClassNotFoundException e) { } if (c == null) c = findClass(n); return c; }
    protected Class<?> findClass(String n) throws ClassNotFoundException { throw new ClassNotFoundException(n); }
    protected final Class<?> findLoadedClass(String n) { return Class.find(n, false); } protected final Class<?> findSystemClass(String n) throws ClassNotFoundException { return Class.forName(n, false, null); }
    protected final Class<?> defineClass(byte[] b, int o, int l) { throw new UnsupportedOperationException("can't load this type of class file"); } protected final Class<?> defineClass(String n, byte[] b, int o, int l) { return defineClass(b, o, l); } protected final Class<?> defineClass(String n, byte[] b, int o, int l, ProtectionDomain d) { return defineClass(b, o, l); }
    public final ClassLoader getParent() { return parent; }
    private static native byte[] entry(String n);         // a file inside the APK
    public InputStream getResourceAsStream(String n) { byte[] b = entry(n); return b == null ? null : new ByteArrayInputStream(b); } public static InputStream getSystemResourceAsStream(String n) { return getSystemClassLoader().getResourceAsStream(n); }
    public URL getResource(String n) { return findResource(n); } public Enumeration<URL> getResources(String n) throws IOException { return findResources(n); } protected URL findResource(String n) { return null; } protected Enumeration<URL> findResources(String n) throws IOException { return Collections.emptyEnumeration(); } public static URL getSystemResource(String n) { return null; } public static Enumeration<URL> getSystemResources(String n) throws IOException { return Collections.emptyEnumeration(); }
    protected String findLibrary(String n) { return null; } protected final void resolveClass(Class<?> c) {} protected final void setSigners(Class<?> c, Object[] s) {}
    Package packageFor(String n) { synchronized (pk) { Package p = pk.get(n); if (p == null) { p = new Package(this, n, null, null, null, null, null, null, null); pk.put(n, p); } return p; } }
    protected Package getPackage(String n) { return packageFor(n); } protected Package[] getPackages() { return new Package[0]; } protected Package definePackage(String n, String a, String b, String c, String d, String e, String f, URL s) { return packageFor(n); }
    public void setClassAssertionStatus(String c, boolean e) {} public void setPackageAssertionStatus(String c, boolean e) {} public void setDefaultAssertionStatus(boolean e) {} public void clearAssertionStatus() {}
}
