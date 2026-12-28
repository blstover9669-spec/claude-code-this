package android.os;
import java.util.Map;
/** Every system service lives inside the app's own virtual machine; see sansas.app.Services. */
public final class ServiceManager {
    public static IBinder getService(String name) { return sansas.app.Services.binder(name); }
    public static IBinder checkService(String name) { return getService(name); }
    public static void addService(String name, IBinder service) {} public static void addService(String name, IBinder service, boolean isolated) {}
    public static String[] listServices() { return new String[0]; } public static void initServiceCache(Map<String, IBinder> cache) {}
}
