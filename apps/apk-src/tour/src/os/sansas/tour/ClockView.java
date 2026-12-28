package os.sansas.tour;
import android.content.Context; import android.graphics.*; import android.util.AttributeSet; import android.view.View; import java.util.Calendar;
/** A clock drawn on a Canvas, moving once per frame. */
public class ClockView extends View {
    private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG); private boolean dark; private Shader face; private final Path hand = new Path();
    public ClockView(Context c, AttributeSet a) { super(c, a); }
    void setDark(boolean d) { dark = d; face = null; invalidate(); }
    @Override protected void onSizeChanged(int w, int h, int a, int b) { face = null; }
    @Override protected void onDraw(Canvas c) {
        float w = getWidth(), h = getHeight(), r = Math.min(w, h) * 0.46f; c.save(); c.translate(w / 2, h / 2); if (face == null) face = new RadialGradient(0, -r / 3, r * 1.4f, dark ? 0xFF455A64 : 0xFFFFFFFF, dark ? 0xFF102027 : 0xFFB2DFDB, Shader.TileMode.CLAMP);
        p.setShader(face); p.setStyle(Paint.Style.FILL); c.drawCircle(0, 0, r, p); p.setShader(null); p.setStyle(Paint.Style.STROKE); p.setStrokeWidth(4); p.setColor(0xFF009688); c.drawCircle(0, 0, r, p); p.setStrokeCap(Paint.Cap.ROUND);
        for (int i = 0; i < 12; i++) { c.save(); c.rotate(i * 30); c.drawLine(0, -r * 0.92f, 0, -r * 0.82f, p); c.restore(); } Calendar n = Calendar.getInstance(); float s = n.get(Calendar.SECOND) + n.get(Calendar.MILLISECOND) / 1000f, m = n.get(Calendar.MINUTE) + s / 60, o = n.get(Calendar.HOUR) + m / 60; int k = dark ? 0xFFECEFF1 : 0xFF263238;
        hand(c, o * 30, r * 0.5f, 8, k); hand(c, m * 6, r * 0.75f, 5, k); hand(c, s * 6, r * 0.82f, 2.5f, 0xFFE53935); c.restore(); postInvalidateDelayed(33);
    }
    private void hand(Canvas c, float deg, float len, float wd, int col) { c.save(); c.rotate(deg); p.setColor(col); p.setStyle(Paint.Style.FILL); hand.reset(); hand.addRoundRect(new RectF(-wd / 2, -len, wd / 2, len * 0.15f), wd / 2, wd / 2, Path.Direction.CW); c.drawPath(hand, p); c.restore(); }
}
