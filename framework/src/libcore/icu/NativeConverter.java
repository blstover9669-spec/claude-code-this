package libcore.icu;
import java.nio.charset.*;
public final class NativeConverter {
    public static Charset charsetForName(String n) { return SansasCharset.of(n); } public static String[] getAvailableCharsetNames() { return SansasCharset.NAMES.clone(); } public static boolean contains(String a, String b) { return a.equals(b) || a.startsWith("UTF"); }
    public static long openConverter(String n) { return 0; } public static void closeConverter(long a) {} public static void resetByteToChar(long a) {} public static void resetCharToByte(long a) {}
}
