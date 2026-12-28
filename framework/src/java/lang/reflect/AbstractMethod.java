package java.lang.reflect;
import java.lang.annotation.Annotation;
import libcore.reflect.*;
/** What methods and constructors share. The virtual machine fills in the fields. */
public abstract class AbstractMethod extends AccessibleObject {
    int peer;                                             // jmethod in the virtual machine
    Class<?> declaringClass; String name; Class<?>[] params; Class<?> ret; Class<?>[] throwsTypes; int flags, index;
    public int getModifiers() { int m = flags & 0xFFFF; if ((flags & 0x20000) != 0) m |= 0x20; return m & 0xF3F; }
    int getAccessFlags() { return flags; }
    boolean isVarArgs() { return (flags & 0x80) != 0; }
    boolean isBridge() { return (flags & 0x40) != 0; }
    boolean isSynthetic() { return (flags & 0x1000) != 0; }
    Class<?> getDeclaringClass() { return declaringClass; }
    public int getDexMethodIndex() { return index; }
    public Class<?>[] getParameterTypes() { return params.clone(); }
    public Class<?>[] getExceptionTypes() { return throwsTypes == null ? new Class<?>[0] : throwsTypes.clone(); }
    public Annotation[] getDeclaredAnnotations() { return VmAnnotations.of(declaringClass, 2, index); }
    public Annotation[][] getParameterAnnotations() { return VmAnnotations.params(declaringClass, index, params.length); }
    native String signature();
    GenericSignatureParser parse() { GenericSignatureParser p = new GenericSignatureParser(ClassLoader.getSystemClassLoader()); String s = signature(); if (this instanceof Constructor) p.parseForConstructor((GenericDeclaration) this, s, getExceptionTypes()); else p.parseForMethod((GenericDeclaration) this, s, getExceptionTypes()); return p; }
    public Type[] getGenericParameterTypes() { return signature() == null ? getParameterTypes() : Types.getTypeArray(parse().parameterTypes, false); }
    public Type[] getGenericExceptionTypes() { return signature() == null ? getExceptionTypes() : Types.getTypeArray(parse().exceptionTypes, false); }
    static String list(Class<?>[] c) { StringBuilder b = new StringBuilder("("); for (int i = 0; i < c.length; i++) { if (i > 0) b.append(','); b.append(typeName(c[i])); } return b.append(')').toString(); }
    static String typeName(Class<?> c) { return c.isArray() ? typeName(c.getComponentType()) + "[]" : c.getName(); }
    native Object call(Object self, Object[] args) throws InvocationTargetException, IllegalAccessException;
}
