package io.github.jmacailao.hospitalsim;

import android.app.Activity;
import android.app.NotificationManager;
import android.content.ActivityNotFoundException;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.OpenableColumns;
import android.util.Base64;
import android.webkit.JavascriptInterface;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;

/** Shows the game from files inside the app and gives it phone files and one reminder. */
public class MainActivity extends Activity {
    // Google keeps this address free for files inside an app. A fixed address keeps the saved hospital.
    static final String HOME = "https://appassets.androidplatform.net/";
    private static final int LINK = 1, COPY = 2, PICK = 3, ASK = 4;
    private WebView web;
    private byte[] copy;
    private ValueCallback<Uri[]> picked;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        web = new WebView(this);
        web.setBackgroundColor(0xff102139);
        WebSettings set = web.getSettings();
        set.setJavaScriptEnabled(true);
        set.setDomStorageEnabled(true);
        set.setMediaPlaybackRequiresUserGesture(false);
        set.setTextZoom(100);
        set.setAllowFileAccess(false);
        set.setAllowContentAccess(true);
        web.setOverScrollMode(WebView.OVER_SCROLL_NEVER);
        web.setWebViewClient(new Files());
        web.setWebChromeClient(new Picker());
        web.addJavascriptInterface(new Bridge(), "AndroidApp");
        setContentView(web);
        web.loadUrl(HOME + "index.html");
    }

    @Override
    protected void onStart() {
        super.onStart();
        Reminder.stop(this);
    }

    @Override
    protected void onResume() {
        super.onResume();
        web.onResume();
    }

    @Override
    protected void onPause() {
        web.onPause();
        super.onPause();
    }

    @Override
    protected void onStop() {
        Reminder.start(this);
        super.onStop();
    }

    @Override
    protected void onDestroy() {
        web.destroy();
        super.onDestroy();
    }

    @Override
    public void onBackPressed() {
        web.evaluateJavascript("!!(window.appBack&&appBack())", new ValueCallback<String>() {
            @Override
            public void onReceiveValue(String used) {
                if (!"true".equals(used)) moveTaskToBack(true);
            }
        });
    }

    /** Files of the game come from the app itself. Nothing else is loaded. */
    private class Files extends WebViewClient {
        @Override
        public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest q) {
            return serve(q.getUrl());
        }

        @Override
        @SuppressWarnings("deprecation")
        public boolean shouldOverrideUrlLoading(WebView v, String url) {
            return !url.startsWith(HOME);
        }
    }

    WebResourceResponse serve(Uri url) {
        String s = url.toString();
        if (s.startsWith("data:") || s.startsWith("blob:")) return null;
        String name = url.getPath() == null ? "" : url.getPath().replaceFirst("^/", "");
        if (name.isEmpty()) name = "index.html";
        if (s.startsWith(HOME) && !name.contains("/")) try {
            InputStream in = getAssets().open(name);
            String type = name.endsWith(".html") ? "text/html" : name.endsWith(".png") ? "image/png" : name.endsWith(".js") ? "text/javascript" : "application/json";
            return new WebResourceResponse(type, type.startsWith("image") ? null : "utf-8", in);
        } catch (IOException e) {
            // Falls through to "not found"
        }
        return new WebResourceResponse("text/plain", "utf-8", 404, "Not Found", null, new ByteArrayInputStream(new byte[0]));
    }

    private class Picker extends WebChromeClient {
        @Override
        public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> back, FileChooserParams how) {
            if (picked != null) picked.onReceiveValue(null);
            picked = back;
            Intent in = new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*");
            if (!open(in, PICK)) {
                picked = null;
                return false;
            }
            return true;
        }
    }

    private boolean open(Intent in, int code) {
        try {
            startActivityForResult(in, code);
            return true;
        } catch (ActivityNotFoundException e) {
            return false;
        }
    }

    private static Intent create(String name, String type) {
        return new Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(type).putExtra(Intent.EXTRA_TITLE, name);
    }

    private void tell(final String call) {
        runOnUiThread(new Runnable() {
            @Override
            public void run() {
                web.evaluateJavascript(call, null);
            }
        });
    }

    @Override
    protected void onActivityResult(int code, int result, Intent data) {
        Uri uri = result == RESULT_OK && data != null ? data.getData() : null;
        if (code == PICK) {
            if (picked != null) picked.onReceiveValue(uri == null ? null : new Uri[]{uri});
            picked = null;
        } else if (code == COPY) {
            boolean ok = uri != null && copy != null && write(uri, copy);
            copy = null;
            tell("window.appDone&&appDone('copy'," + ok + ")");
        } else if (code == LINK) {
            boolean ok = false;
            if (uri != null) try {
                getContentResolver().takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
                forget();
                Reminder.prefs(this).edit().putString("file", uri.toString()).putString("fileName", nameOf(uri)).apply();
                ok = true;
            } catch (SecurityException e) {
                // This place does not allow saving again later
            }
            tell("window.appDone&&appDone('link'," + ok + ")");
        }
    }

    private String nameOf(Uri uri) {
        try (Cursor c = getContentResolver().query(uri, new String[]{OpenableColumns.DISPLAY_NAME}, null, null, null)) {
            if (c != null && c.moveToFirst() && c.getString(0) != null) return c.getString(0);
        } catch (RuntimeException e) {
            // The name is only for show
        }
        return "pixel-hospital-save.txt";
    }

    private boolean write(Uri uri, byte[] bytes) {
        try (OutputStream out = getContentResolver().openOutputStream(uri, "wt")) {
            if (out == null) return false;
            out.write(bytes);
            return true;
        } catch (IOException | RuntimeException e) {
            return false;
        }
    }

    private void forget() {
        String old = Reminder.prefs(this).getString("file", null);
        if (old != null) try {
            getContentResolver().releasePersistableUriPermission(Uri.parse(old), Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
        } catch (SecurityException e) {
            // Already gone
        }
        Reminder.prefs(this).edit().remove("file").remove("fileName").apply();
    }

    private boolean mayNotify() {
        if (Build.VERSION.SDK_INT >= 33) return checkSelfPermission("android.permission.POST_NOTIFICATIONS") == PackageManager.PERMISSION_GRANTED;
        if (Build.VERSION.SDK_INT >= 24) try {
            return (Boolean) NotificationManager.class.getMethod("areNotificationsEnabled").invoke(getSystemService(Context.NOTIFICATION_SERVICE));
        } catch (ReflectiveOperationException e) {
            return true;
        }
        return true;
    }

    private void remind(boolean on) {
        Reminder.prefs(this).edit().putBoolean("remind", on).apply();
        tell("window.appDone&&appDone('remind'," + on + ")");
    }

    @Override
    public void onRequestPermissionsResult(int code, String[] names, int[] results) {
        if (code == ASK) remind(results.length > 0 && results[0] == PackageManager.PERMISSION_GRANTED);
    }

    /** What the game may ask the phone to do. These run outside the main thread. */
    class Bridge {
        @JavascriptInterface
        public void linkFile(final String name) {
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    if (!open(create(name, "text/plain"), LINK)) tell("window.appDone&&appDone('link',false)");
                }
            });
        }

        @JavascriptInterface
        public String linkedName() {
            return Reminder.prefs(MainActivity.this).getString("fileName", "");
        }

        @JavascriptInterface
        public boolean writeLinked(String text) {
            String uri = Reminder.prefs(MainActivity.this).getString("file", null);
            return uri != null && write(Uri.parse(uri), text.getBytes(StandardCharsets.UTF_8));
        }

        @JavascriptInterface
        public void unlink() {
            forget();
        }

        @JavascriptInterface
        public void saveCopy(final String name, final String type, final String base64) {
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    copy = Base64.decode(base64, Base64.DEFAULT);
                    if (!open(create(name, type), COPY)) tell("window.appDone&&appDone('copy',false)");
                }
            });
        }

        @JavascriptInterface
        public boolean reminderOn() {
            return Reminder.prefs(MainActivity.this).getBoolean("remind", false) && mayNotify();
        }

        @JavascriptInterface
        public void setReminder(final boolean on, String title, String text) {
            Reminder.prefs(MainActivity.this).edit().putString("title", title).putString("text", text).apply();
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    if (on && !mayNotify() && Build.VERSION.SDK_INT >= 33) requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"}, ASK);
                    else remind(on && mayNotify());
                }
            });
        }
    }
}
