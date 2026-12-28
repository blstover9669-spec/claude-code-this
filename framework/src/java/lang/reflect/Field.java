package java.lang.reflect;
import java.lang.annotation.Annotation;
import java.util.Comparator;
import libcore.reflect.*;
public final class Field extends AccessibleObject implements Member {
    public static final Comparator<Field> ORDER_BY_NAME_AND_DECLARING_CLASS = new Comparator<Field>() { public int compare(Field a, Field b) { if (a == b) return 0; int c = a.getName().compareTo(b.getName()); return c != 0 ? c : a.declaringClass.getName().compareTo(b.declaringClass.getName()); } };
    int peer; Class<?> declaringClass; String name; Class<?> type; int flags, index;
    private Field() {}
    public Class<?> getDeclaringClass() { return declaringClass; } public String getName() { return name; } public Class<?> getType() { return type; }
    public int getModifiers() { return flags & 0xFFFF; } public boolean isSynthetic() { return (flags & 0x1000) != 0; } public boolean isEnumConstant() { return (flags & 0x4000) != 0; } public int getDexFieldIndex() { return index; } public native int getOffset();
    public Annotation[] getDeclaredAnnotations() { return VmAnnotations.of(declaringClass, 1, index); }
    private native String signature();
    public Type getGenericType() { String s = signature(); if (s == null) return type; GenericSignatureParser p = new GenericSignatureParser(ClassLoader.getSystemClassLoader()); p.parseForField(declaringClass, s); return Types.getType(p.fieldType); }
    private native long raw(Object o); private native Object ref(Object o); private native void setRaw(Object o, long v); private native void setRef(Object o, Object v);
    private void check(Object o) { if ((flags & 8) == 0) { if (o == null) throw new NullPointerException("null receiver"); if (!declaringClass.isInstance(o)) throw new IllegalArgumentException("Expected receiver of type " + declaringClass.getName() + ", but got " + o.getClass().getName()); } }
    private IllegalArgumentException bad(String w) { return new IllegalArgumentException("Field " + declaringClass.getName() + "." + name + " is " + type.getName() + ", not " + w); }
    public Object get(Object o) throws IllegalAccessException {
        check(o); if (!type.isPrimitive()) return ref(o); long v = raw(o);
        if (type == int.class) return Integer.valueOf((int) v); if (type == boolean.class) return Boolean.valueOf(v != 0); if (type == long.class) return Long.valueOf(v); if (type == float.class) return Float.valueOf(Float.intBitsToFloat((int) v)); if (type == double.class) return Double.valueOf(Double.longBitsToDouble(v));
        if (type == byte.class) return Byte.valueOf((byte) v); if (type == char.class) return Character.valueOf((char) v); return Short.valueOf((short) v);
    }
    public boolean getBoolean(Object o) throws IllegalAccessException { check(o); if (type != boolean.class) throw bad("boolean"); return raw(o) != 0; }
    public byte getByte(Object o) throws IllegalAccessException { check(o); if (type != byte.class) throw bad("byte"); return (byte) raw(o); }
    public char getChar(Object o) throws IllegalAccessException { check(o); if (type != char.class) throw bad("char"); return (char) raw(o); }
    public short getShort(Object o) throws IllegalAccessException { check(o); if (type != short.class && type != byte.class) throw bad("short"); return (short) raw(o); }
    public int getInt(Object o) throws IllegalAccessException { check(o); if (type != int.class && type != short.class && type != char.class && type != byte.class) throw bad("int"); return (int) raw(o); }
    public long getLong(Object o) throws IllegalAccessException { if (type == long.class) { check(o); return raw(o); } return getInt(o); }
    public float getFloat(Object o) throws IllegalAccessException { if (type == float.class) { check(o); return Float.intBitsToFloat((int) raw(o)); } return getLong(o); }
    public double getDouble(Object o) throws IllegalAccessException { if (type == double.class) { check(o); return Double.longBitsToDouble(raw(o)); } return getFloat(o); }
    public void set(Object o, Object v) throws IllegalAccessException {
        check(o); if (!type.isPrimitive()) { if (v != null && !type.isInstance(v)) throw bad(v.getClass().getName()); setRef(o, v); return; }
        if (v == null) throw bad("null"); if (type == boolean.class) setRaw(o, ((Boolean) v) ? 1 : 0); else if (type == char.class) setRaw(o, (Character) v); else if (type == float.class) setRaw(o, Float.floatToRawIntBits(((Number) v).floatValue())); else if (type == double.class) setRaw(o, Double.doubleToRawLongBits(((Number) v).doubleValue())); else setRaw(o, v instanceof Character ? (Character) v : ((Number) v).longValue());
    }
    public void setBoolean(Object o, boolean v) throws IllegalAccessException { set(o, v); } public void setByte(Object o, byte v) throws IllegalAccessException { set(o, v); } public void setChar(Object o, char v) throws IllegalAccessException { set(o, v); } public void setShort(Object o, short v) throws IllegalAccessException { set(o, v); }
    public void setInt(Object o, int v) throws IllegalAccessException { set(o, v); } public void setLong(Object o, long v) throws IllegalAccessException { set(o, v); } public void setFloat(Object o, float v) throws IllegalAccessException { set(o, v); } public void setDouble(Object o, double v) throws IllegalAccessException { set(o, v); }
    public int hashCode() { return name.hashCode() ^ declaringClass.getName().hashCode(); } public boolean equals(Object o) { return o instanceof Field && ((Field) o).peer == peer; }
    public String toString() { String m = Modifier.toString(getModifiers()); return (m.isEmpty() ? "" : m + " ") + AbstractMethod.typeName(type) + " " + declaringClass.getName() + "." + name; } public String toGenericString() { return toString(); }
}
