package kathaus.skyrimds;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.graphics.Color;
import android.os.Bundle;
import android.view.View;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import org.json.JSONObject;

import java.io.IOException;

public final class MainActivity extends Activity {
    private static final String HOST = "skyrimds.invalid";

    private WebView web;
    private LineLink link;
    private boolean loaded;
    private boolean connected;
    private String stats;
    private String items;

    @Override
    @SuppressLint("SetJavaScriptEnabled")
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        if (GameFolder.moveToSecondScreen(this)) return;
        // The game on the other screen keeps the controller.
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                | WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        web = new WebView(this);
        web.setBackgroundColor(Color.BLACK);
        web.setSystemUiVisibility(View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY | View.SYSTEM_UI_FLAG_FULLSCREEN
                | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_LAYOUT_STABLE);
        web.getSettings().setJavaScriptEnabled(true);
        web.getSettings().setDomStorageEnabled(true);
        web.addJavascriptInterface(this, "SkyrimDS");
        web.setWebViewClient(new Pages());
        setContentView(web);
        web.loadUrl("https://" + HOST + "/index.html");
        GameFolder.askForAccess(this);
        link = new LineLink(() -> GameFolder.find(this), new LineLink.Listener() {
            @Override
            public void connected(boolean now) {
                runOnUiThread(() -> {
                    connected = now;
                    stats = null;
                    items = null;
                    showStatus();
                });
            }

            @Override
            public void line(String line) {
                runOnUiThread(() -> {
                    if (line.startsWith("S ")) stats = line;
                    else if (line.startsWith("I ")) items = line;
                    show(line);
                });
            }
        });
    }

    @Override
    public void onTopResumedActivityChanged(boolean onTop) {
        super.onTopResumedActivityChanged(onTop);
        GiveFocusBackActivity.onTopChanged(this, onTop);
    }

    @Override
    protected void onDestroy() {
        GameFolder.closed(this);
        if (link != null) link.stop();
        if (web != null) web.destroy();
        super.onDestroy();
    }

    @JavascriptInterface
    public boolean send(String line) {
        return link.send(line);
    }

    private void showStatus() {
        if (loaded) web.evaluateJavascript("skyrimds.status('" + (connected ? "connected" : "waiting") + "')", null);
    }

    private void show(String line) {
        if (loaded && line != null) web.evaluateJavascript("skyrimds.line(" + JSONObject.quote(line) + ")", null);
    }

    private final class Pages extends WebViewClient {
        @Override
        public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
            if (!HOST.equals(request.getUrl().getHost())) return new WebResourceResponse("text/plain", "utf-8", null);
            String path = request.getUrl().getPath();
            try {
                return new WebResourceResponse(typeOf(path), "utf-8", getAssets().open("page" + path));
            } catch (IOException missing) {
                return new WebResourceResponse("text/plain", "utf-8", null);
            }
        }

        @Override
        public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
            return true;
        }

        @Override
        public void onPageFinished(WebView view, String url) {
            loaded = true;
            showStatus();
            show(stats);
            show(items);
        }

        private String typeOf(String path) {
            String end = path.substring(path.lastIndexOf('.') + 1);
            switch (end) {
                case "html": return "text/html";
                case "js": return "text/javascript";
                case "css": return "text/css";
                case "svg": return "image/svg+xml";
                case "woff2": return "font/woff2";
                default: return "application/octet-stream";
            }
        }
    }
}
