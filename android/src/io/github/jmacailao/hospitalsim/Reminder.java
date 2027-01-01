package io.github.jmacailao.hospitalsim;

import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;

/** One message, eight hours after the player left: the hospital's coins are full. */
public class Reminder extends BroadcastReceiver {
    static final long FULL = 8 * 60 * 60 * 1000L;
    private static final String CHANNEL = "coins";

    static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences("app", Context.MODE_PRIVATE);
    }

    private static PendingIntent alarm(Context c) {
        return PendingIntent.getBroadcast(c, 1, new Intent(c, Reminder.class),
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    static void start(Context c) {
        if (!prefs(c).getBoolean("remind", false)) return;
        AlarmManager m = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        m.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, System.currentTimeMillis() + FULL, alarm(c));
    }

    static void stop(Context c) {
        ((AlarmManager) c.getSystemService(Context.ALARM_SERVICE)).cancel(alarm(c));
        ((NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE)).cancel(1);
    }

    @Override
    public void onReceive(Context c, Intent in) {
        SharedPreferences p = prefs(c);
        if (!p.getBoolean("remind", false)) return;
        NotificationManager m = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
        Notification.Builder b = new Notification.Builder(c)
                .setSmallIcon(R.drawable.note)
                .setColor(0xff1f9d6b)
                .setContentTitle(p.getString("title", "Your coins are ready!"))
                .setContentText(p.getString("text", "Open the hospital to claim them."))
                .setAutoCancel(true)
                .setContentIntent(PendingIntent.getActivity(c, 2, new Intent(c, MainActivity.class),
                        PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
        if (Build.VERSION.SDK_INT >= 26) {
            // The build uses an older Android library, so newer calls go by name
            try {
                Class<?> k = Class.forName("android.app.NotificationChannel");
                Object ch = k.getConstructor(String.class, CharSequence.class, int.class).newInstance(CHANNEL, "Coins ready", 3);
                NotificationManager.class.getMethod("createNotificationChannel", k).invoke(m, ch);
                Notification.Builder.class.getMethod("setChannelId", String.class).invoke(b, CHANNEL);
            } catch (ReflectiveOperationException e) {
                return;
            }
        }
        m.notify(1, b.build());
    }
}
