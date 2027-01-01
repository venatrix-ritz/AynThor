package kathaus.skyrimds;

import android.app.Activity;
import android.app.ActivityOptions;
import android.content.Intent;
import android.hardware.display.DisplayManager;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.provider.Settings;
import android.view.Display;

import java.io.File;

/** Finds the Android port's Skyrim folder and puts the companion on the second screen. */
final class GameFolder {
    private static final String[] PARENTS = {"", "Shared/AndroidGames", "home/armada/Shared/AndroidGames", "Download"};
    private static final String[] NAMES = {"Skyrim", "The Elder Scrolls V Skyrim"};

    private static Activity shown;

    private GameFolder() {
    }

    /** The folder the port used last: it keeps its log in port/log.txt next to the game. */
    static File find(Activity activity) {
        File best = null;
        long bestTime = -1;
        File[] storages = {Environment.getExternalStorageDirectory()};
        File[] volumes = new File("/storage").listFiles();
        for (File[] group : new File[][] {storages, volumes == null ? new File[0] : volumes}) {
            for (File storage : group) {
                for (String parent : PARENTS) {
                    for (String name : NAMES) {
                        File folder = new File(new File(storage, parent), name);
                        if (!new File(folder, "TESV.exe").exists()) continue;
                        long time = new File(folder, "port/log.txt").lastModified();
                        if (time > bestTime) {
                            best = folder;
                            bestTime = time;
                        }
                    }
                }
            }
        }
        return best;
    }

    static void askForAccess(Activity activity) {
        if (Build.VERSION.SDK_INT < 30 || Environment.isExternalStorageManager()) return;
        activity.startActivity(new Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                Uri.parse("package:" + activity.getPackageName())));
    }

    static boolean moveToSecondScreen(Activity activity) {
        if (activity.getWindowManager().getDefaultDisplay().getDisplayId() != Display.DEFAULT_DISPLAY) {
            showOnly(activity);
            return false;
        }
        for (Display display : activity.getSystemService(DisplayManager.class)
                .getDisplays(DisplayManager.DISPLAY_CATEGORY_PRESENTATION)) {
            Intent again = new Intent(activity, activity.getClass())
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_MULTIPLE_TASK);
            activity.startActivity(again, ActivityOptions.makeBasic()
                    .setLaunchDisplayId(display.getDisplayId()).toBundle());
            activity.finish();
            return true;
        }
        showOnly(activity);
        return false;
    }

    /** Opening the companion again replaces the copy that is already there. */
    private static void showOnly(Activity activity) {
        if (shown != null && shown != activity) shown.finishAndRemoveTask();
        shown = activity;
    }

    static void closed(Activity activity) {
        if (shown == activity) shown = null;
    }
}
