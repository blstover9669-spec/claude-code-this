package libcore.icu;
import java.util.Locale;
public final class NativePluralRules { public static final int ZERO = 0, ONE = 1, TWO = 2, FEW = 3, MANY = 4, OTHER = 5; private static final NativePluralRules I = new NativePluralRules(); public static NativePluralRules forLocale(Locale l) { return I; } public int quantityForInt(int v) { return v == 1 ? ONE : OTHER; } }
