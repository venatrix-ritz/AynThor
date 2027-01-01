package kathaus.skyrimds;

import android.app.Activity;
import android.app.ActivityOptions;
import android.content.Intent;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.view.Display;

/** Android sends the buttons to another display only after a touch or a started activity there, so this empty one is started. */
public final class GiveFocusBackActivity extends Activity {
    private static final long AFTER_OPENING_MS = 300;
    /** Another app that keeps pulling the buttons down must not make this run nonstop. */
    private static final long AT_MOST_EVERY_MS = 2000;
    private static final Handler HANDLER = new Handler(Looper.getMainLooper());
    private static long lastTime = -AT_MOST_EVERY_MS;

    static void onTopChanged(Activity companion, boolean onTop) {
        HANDLER.removeCallbacksAndMessages(null);
        if (!onTop) return;
        long wait = lastTime + AT_MOST_EVERY_MS - SystemClock.elapsedRealtime();
        HANDLER.postDelayed(() -> start(companion), Math.max(AFTER_OPENING_MS, wait));
    }

    @SuppressWarnings("deprecation")
    private static void start(Activity companion) {
        if (companion.isFinishing()
                || companion.getWindowManager().getDefaultDisplay().getDisplayId() == Display.DEFAULT_DISPLAY) return;
        lastTime = SystemClock.elapsedRealtime();
        companion.startActivity(new Intent(companion, GiveFocusBackActivity.class)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_NO_ANIMATION),
                ActivityOptions.makeBasic().setLaunchDisplayId(Display.DEFAULT_DISPLAY).toBundle());
    }

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        finish();
    }
}
