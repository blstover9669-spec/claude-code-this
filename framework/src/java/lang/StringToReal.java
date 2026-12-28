package java.lang;
final class StringToReal {
    private static native double parse(String s);         // NaN bits 1 mark "not a number text"
    public static double parseDouble(String s) { if (s == null) throw new NullPointerException("s == null"); double d = parse(s); if (Double.doubleToRawLongBits(d) == 0x7ff8000000000badL) throw new NumberFormatException("Invalid double: \"" + s + "\""); return d; }
    public static float parseFloat(String s) { if (s == null) throw new NullPointerException("s == null"); double d = parse(s); if (Double.doubleToRawLongBits(d) == 0x7ff8000000000badL) throw new NumberFormatException("Invalid float: \"" + s + "\""); return (float) d; }
}
