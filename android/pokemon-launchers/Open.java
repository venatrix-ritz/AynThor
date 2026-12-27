package kathaus.pokemon.@G@;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.os.Bundle;
import android.widget.Toast;

public class Open extends Activity {
    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        Intent intent = new Intent(Intent.ACTION_MAIN)
                .setClassName("com.theboisclub.pokemonred", "org.love2d.android.GameActivity")
                .putExtra("game", "@G@")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        try {
            startActivity(intent);
        } catch (ActivityNotFoundException e) {
            Toast.makeText(this, "Gen1Recomp is not installed", Toast.LENGTH_LONG).show();
        }
        finish();
    }
}
