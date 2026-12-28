package dalvik.system;
import java.io.File;
public class BaseDexClassLoader extends ClassLoader {
    public BaseDexClassLoader(String path, File opt, String lib, ClassLoader parent) { super(parent); }
    @Override protected Class<?> findClass(String n) throws ClassNotFoundException { throw new ClassNotFoundException("Didn't find class \"" + n + "\""); }
    @Override public String findLibrary(String n) { return null; } public String getLdLibraryPath() { return ""; } @Override public String toString() { return getClass().getName(); }
}
