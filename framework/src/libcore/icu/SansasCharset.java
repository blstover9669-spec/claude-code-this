package libcore.icu;
import java.nio.*; import java.nio.charset.*;
/** UTF-8, UTF-16, Latin-1 and ASCII in plain Java. */
final class SansasCharset extends Charset {
    static final String[] NAMES = { "UTF-8", "ISO-8859-1", "US-ASCII", "UTF-16", "UTF-16BE", "UTF-16LE" };
    private final int k; private SansasCharset(int k, String[] alias) { super(NAMES[k], alias); this.k = k; }
    static Charset of(String n) { String u = n.toUpperCase(java.util.Locale.US); for (int i = 0; i < 6; i++) if (u.equals(NAMES[i])) return new SansasCharset(i, null); if (u.equals("UTF8")) return new SansasCharset(0, null); if (u.equals("LATIN1") || u.equals("ISO8859_1") || u.equals("ISO8859-1") || u.equals("WINDOWS-1252") || u.equals("CP1252")) return new SansasCharset(1, null); if (u.equals("ASCII")) return new SansasCharset(2, null); return null; }
    public boolean contains(Charset c) { return k == 0 || k > 2 || c.name().equals(name()) || c.name().equals("US-ASCII"); }
    public CharsetDecoder newDecoder() { return new Dec(this, k); } public CharsetEncoder newEncoder() { return new Enc(this, k); }
    private static final class Dec extends CharsetDecoder {
        private final int k; private boolean le, first = true; Dec(Charset c, int k) { super(c, k > 2 ? 0.5f : 1, 1); this.k = k; le = k == 5; } protected void implReset() { first = true; le = k == 5; }
        protected CoderResult decodeLoop(ByteBuffer in, CharBuffer out) {
            while (in.hasRemaining()) {
                int p = in.position(), b = in.get() & 255, c, n = 0;
                if (k > 2) { if (!in.hasRemaining()) { in.position(p); return CoderResult.UNDERFLOW; } int b2 = in.get() & 255; c = le ? b2 << 8 | b : b << 8 | b2; if (first) { first = false; if (k == 3 && c == 0xFFFE) { le = true; continue; } if (k == 3 && c == 0xFEFF) continue; } if (!out.hasRemaining()) { in.position(p); return CoderResult.OVERFLOW; } out.put((char) c); continue; }
                if (k == 1 || b < 128) c = b; else if (k == 2) { in.position(p); return CoderResult.malformedForLength(1); }
                else {
                    if (b >= 0xC2 && b < 0xE0) { c = b & 31; n = 1; } else if (b >= 0xE0 && b < 0xF0) { c = b & 15; n = 2; } else if (b >= 0xF0 && b < 0xF5) { c = b & 7; n = 3; } else { in.position(p); return CoderResult.malformedForLength(1); }
                    if (in.remaining() < n) { in.position(p); return CoderResult.UNDERFLOW; } for (int i = 0; i < n; i++) { int x = in.get(); if ((x & 0xC0) != 0x80) { in.position(p); return CoderResult.malformedForLength(i + 1); } c = c << 6 | x & 63; }
                }
                if (out.remaining() < (c > 0xFFFF ? 2 : 1)) { in.position(p); return CoderResult.OVERFLOW; } if (c > 0xFFFF) { c -= 0x10000; out.put((char) (0xD800 | c >> 10)); out.put((char) (0xDC00 | c & 1023)); } else out.put((char) c);
            }
            return CoderResult.UNDERFLOW;
        }
    }
    private static final class Enc extends CharsetEncoder {
        private final int k; private boolean first = true; Enc(Charset c, int k) { super(c, k == 0 ? 1.1f : k > 2 ? 2 : 1, k == 0 ? 4 : k > 2 ? 4 : 1, k > 2 ? new byte[] { (byte) 0xFF, (byte) 0xFD } : new byte[] { '?' }); this.k = k; } protected void implReset() { first = true; } public boolean isLegalReplacement(byte[] r) { return true; }
        protected CoderResult encodeLoop(CharBuffer in, ByteBuffer out) {
            while (in.hasRemaining()) {
                int p = in.position(), c = in.get();
                if (k > 2) { if (out.remaining() < (first && k == 3 ? 4 : 2)) { in.position(p); return CoderResult.OVERFLOW; } if (first && k == 3) { out.put((byte) 0xFE); out.put((byte) 0xFF); } first = false; if (k == 5) { out.put((byte) c); out.put((byte) (c >> 8)); } else { out.put((byte) (c >> 8)); out.put((byte) c); } continue; }
                if (c >= 0xD800 && c < 0xE000) { if (c >= 0xDC00) { in.position(p); return CoderResult.malformedForLength(1); } if (!in.hasRemaining()) { in.position(p); return CoderResult.UNDERFLOW; } int d = in.get(); if (d < 0xDC00 || d > 0xDFFF) { in.position(p); return CoderResult.malformedForLength(1); } c = 0x10000 + ((c & 1023) << 10) + (d & 1023); }
                int n = c < 128 ? 1 : k == 1 && c < 256 ? 1 : k != 0 ? -1 : c < 0x800 ? 2 : c < 0x10000 ? 3 : 4; if (n < 0) { in.position(p); return CoderResult.unmappableForLength(c > 0xFFFF ? 2 : 1); } if (out.remaining() < n) { in.position(p); return CoderResult.OVERFLOW; }
                if (n == 1) out.put((byte) c); else { out.put((byte) ((n == 2 ? 0xC0 : n == 3 ? 0xE0 : 0xF0) | c >> 6 * (n - 1))); for (int i = n - 2; i >= 0; i--) out.put((byte) (0x80 | c >> 6 * i & 63)); }
            }
            return CoderResult.UNDERFLOW;
        }
    }
}
