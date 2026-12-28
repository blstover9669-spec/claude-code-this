package os.sansas.tour;
import android.app.*; import android.content.*; import android.os.*; import android.view.*; import android.widget.*; import java.util.*;
public class ListScreen extends ListActivity {
    @Override protected void onCreate(Bundle b) { super.onCreate(b); ArrayList<String> l = new ArrayList<String>(); for (int i = 1; i <= 200; i++) l.add("Item " + i); setListAdapter(new ArrayAdapter<String>(this, android.R.layout.simple_list_item_1, l)); }
    @Override protected void onListItemClick(ListView l, View v, int p, long id) { setResult(RESULT_OK, new Intent().putExtra("item", (String) l.getItemAtPosition(p))); finish(); }
}
