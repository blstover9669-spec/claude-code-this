package java.lang.reflect;
import java.util.Comparator;
import libcore.reflect.*;
public final class Constructor<T> extends AbstractMethod implements GenericDeclaration, Member {
    private Constructor() {}
    @SuppressWarnings("unchecked") public Class<T> getDeclaringClass() { return (Class<T>) declaringClass; }
    public String getName() { return declaringClass.getName(); }
    public boolean isVarArgs() { return super.isVarArgs(); } public boolean isSynthetic() { return super.isSynthetic(); }
    @SuppressWarnings("unchecked") public T newInstance(Object... args) throws InstantiationException, IllegalAccessException, IllegalArgumentException, InvocationTargetException {
        int n = args == null ? 0 : args.length; if (n != params.length) throw new IllegalArgumentException("Wrong number of arguments; expected " + params.length + ", got " + n);
        if (Modifier.isAbstract(declaringClass.getModifiers())) throw new InstantiationException("Can't instantiate abstract class " + declaringClass.getName());
        return (T) call(null, args);
    }
    @SuppressWarnings("unchecked") public TypeVariable<Constructor<T>>[] getTypeParameters() { return signature() == null ? new TypeVariable[0] : (TypeVariable<Constructor<T>>[]) parse().formalTypeParameters.clone(); }
    public int hashCode() { return declaringClass.getName().hashCode(); }
    public boolean equals(Object o) { return o instanceof Constructor && ((Constructor<?>) o).peer == peer; }
    public String toString() { String m = Modifier.toString(getModifiers()); return (m.isEmpty() ? "" : m + " ") + declaringClass.getName() + list(params); }
    public String toGenericString() { return toString(); }
}
