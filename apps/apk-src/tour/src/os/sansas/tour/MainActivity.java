package os.sansas.tour;
import android.app.*; import android.content.*; import android.os.*; import android.view.*; import android.widget.*;
public class MainActivity extends Activity {
    private int taps; private TextView count;
    @Override protected void onCreate(Bundle b) {
        super.onCreate(b); setContentView(R.layout.main); count = (TextView) findViewById(R.id.count); taps = getPreferences(MODE_PRIVATE).getInt("taps", 0); show();
        findViewById(R.id.tap).setOnClickListener(new View.OnClickListener() { public void onClick(View v) { taps++; show(); getPreferences(MODE_PRIVATE).edit().putInt("taps", taps).apply(); } });
        final ProgressBar bar = (ProgressBar) findViewById(R.id.bar); ((SeekBar) findViewById(R.id.seek)).setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() { public void onProgressChanged(SeekBar s, int p, boolean u) { bar.setProgress(p); } public void onStartTrackingTouch(SeekBar s) {} public void onStopTrackingTouch(SeekBar s) {} });
        ((Switch) findViewById(R.id.sw)).setOnCheckedChangeListener(new CompoundButton.OnCheckedChangeListener() { public void onCheckedChanged(CompoundButton c, boolean on) { ((ClockView) findViewById(R.id.clock)).setDark(on); } });
        ((CheckBox) findViewById(R.id.check)).setOnCheckedChangeListener(new CompoundButton.OnCheckedChangeListener() { public void onCheckedChanged(CompoundButton c, boolean on) { Toast.makeText(MainActivity.this, on ? "Checked" : "Unchecked", Toast.LENGTH_SHORT).show(); } });
        findViewById(R.id.dlg).setOnClickListener(new View.OnClickListener() { public void onClick(View v) { new AlertDialog.Builder(MainActivity.this).setTitle("Hello " + ((EditText) findViewById(R.id.name)).getText()).setMessage("Android's own dialog, drawn by SansasOS.").setPositiveButton("OK", null).setNegativeButton("Add 10", new DialogInterface.OnClickListener() { public void onClick(DialogInterface d, int w) { taps += 10; show(); } }).show(); } });
        findViewById(R.id.list).setOnClickListener(new View.OnClickListener() { public void onClick(View v) { startActivityForResult(new Intent(MainActivity.this, ListScreen.class), 7); } });
    }
    private void show() { count.setText(getString(R.string.taps, taps)); }
    @Override protected void onActivityResult(int q, int r, Intent d) { if (r == RESULT_OK) Toast.makeText(this, "You picked " + d.getStringExtra("item"), Toast.LENGTH_LONG).show(); }
    @Override public boolean onCreateOptionsMenu(Menu m) { getMenuInflater().inflate(R.menu.main, m); return true; }
    @Override public boolean onOptionsItemSelected(MenuItem i) { if (i.getItemId() == R.id.reset) { taps = 0; show(); return true; } if (i.getItemId() == R.id.about) { Toast.makeText(this, "Android " + Build.VERSION.RELEASE + " on " + Build.MODEL, Toast.LENGTH_SHORT).show(); return true; } return super.onOptionsItemSelected(i); }
}
