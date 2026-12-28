package java.lang;
final class RealToString { private static final RealToString I = new RealToString(); static RealToString getInstance() { return I; }
    private static native String text(double d, boolean f);
    public String doubleToString(double d) { return text(d, false); } public String floatToString(float f) { return text(f, true); }
    public void appendDouble(AbstractStringBuilder b, double d) { b.append0(text(d, false)); } public void appendFloat(AbstractStringBuilder b, float f) { b.append0(text(f, true)); } }
