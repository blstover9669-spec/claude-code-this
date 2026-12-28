package java.lang.reflect;
import java.util.Comparator;
import libcore.reflect.*;
public final class Method extends AbstractMethod implements GenericDeclaration, Member {
    public static final Comparator<Method> ORDER_BY_SIGNATURE = new Comparator<Method>() { public int compare(Method a, Method b) { return a.key().compareTo(b.key()); } };
    private Method() {}
    public String key() { return name + list(params) + ret.getName(); }
    public Class<?> getDeclaringClass() { return declaringClass; }
    public String getName() { return name; }
    public Class<?> getReturnType() { return ret; }
    public boolean isVarArgs() { return super.isVarArgs(); } public boolean isBridge() { return super.isBridge(); } public boolean isSynthetic() { return super.isSynthetic(); }
    public boolean isDefault() { return (flags & 0x40F) == 1 && declaringClass.isInterface(); }
    public native Object getDefaultValue();
    public Object invoke(Object self, Object... args) throws IllegalAccessException, IllegalArgumentException, InvocationTargetException {
        if ((flags & 8) == 0) { if (self == null) throw new NullPointerException("null receiver"); if (!declaringClass.isInstance(self)) throw new IllegalArgumentException("Expected receiver of type " + declaringClass.getName() + ", but got " + self.getClass().getName()); }
        int n = args == null ? 0 : args.length; if (n != params.length) throw new IllegalArgumentException("Wrong number of arguments; expected " + params.length + ", got " + n);
        return call(self, args);
    }
    @SuppressWarnings("unchecked") public TypeVariable<Method>[] getTypeParameters() { return signature() == null ? new TypeVariable[0] : (TypeVariable<Method>[]) parse().formalTypeParameters.clone(); }
    public Type getGenericReturnType() { return signature() == null ? ret : Types.getType(parse().returnType); }
    public int hashCode() { return declaringClass.getName().hashCode() ^ name.hashCode(); }
    public boolean equals(Object o) { return o instanceof Method && ((Method) o).peer == peer; }
    public String toString() { String m = Modifier.toString(getModifiers()); return (m.isEmpty() ? "" : m + " ") + typeName(ret) + " " + declaringClass.getName() + "." + name + list(params); }
    public String toGenericString() { return toString(); }
}
