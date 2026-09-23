package com.example.whattodo.smartreminders;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.app.NotificationManager;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Build;
import android.util.Log;
import android.content.pm.ApplicationInfo;
import org.json.JSONArray;
import org.json.JSONObject;
import java.util.List;
import java.util.Map;

// This schedules only optional launch attempts. flutter_local_notifications owns
// the actionable fallback notification, recurrence stays in Dart's shared helper.
final class CriticalAlarms {
    private static void log(Context context, JSONObject task, String stage, String result) {
        if ((context.getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) == 0) return;
        Log.d("WhatToDoReminder", "stage=native." + stage
                + " series=" + task.optString("seriesId", "legacy")
                + " id=" + task.optInt("id", -1)
                + " due=" + task.optString("dueIso", "legacy")
                + " dueEpochMs=" + task.optLong("due", 0) + " " + result);
    }

    static SharedPreferences preferences(Context context) {
        return context.getSharedPreferences("whattodo_critical", Context.MODE_PRIVATE);
    }

    static synchronized void setEnabled(Context context, boolean enabled) throws Exception {
        SharedPreferences.Editor editor = preferences(context).edit().putBoolean("enabled", enabled);
        if (enabled) editor.putBoolean("consent", true);
        if (!editor.commit()) throw new IllegalStateException("Could not save auto-open setting");
        if (!enabled) sync(context, java.util.Collections.emptyList());
    }

    static JSONArray saved(Context context) throws Exception {
        return new JSONArray(preferences(context).getString("alarms", "[]"));
    }

    private static void save(Context context, JSONArray tasks) throws Exception {
        if (!preferences(context).edit().putString("alarms", tasks.toString()).commit()) {
            throw new IllegalStateException("Could not save critical alarms");
        }
    }

    private static PendingIntent pending(Context context, int id) {
        Intent intent = new Intent(context, CriticalReminderReceiver.class)
                .setData(Uri.parse("whattodo-critical://reminder/" + id))
                .putExtra("id", id);
        return PendingIntent.getBroadcast(context, id, intent,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    private static void schedule(Context context, JSONObject task) throws Exception {
        long due = task.getLong("due");
        if (due <= System.currentTimeMillis()) {
            log(context, task, "schedule", "success=false skipped=past_due");
            return;
        }
        log(context, task, "schedule", "requested=true");
        AlarmManager manager = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        PendingIntent alarm = pending(context, task.getInt("id"));
        try {
            if (Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()) {
                if (Build.VERSION.SDK_INT >= 23) manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, due, alarm);
                else manager.setExact(AlarmManager.RTC_WAKEUP, due, alarm);
                log(context, task, "schedule", "success=true mode=exact delivery=unverified");
                return;
            }
        } catch (SecurityException revoked) {
            log(context, task, "schedule", "exact_denied=true retry=inexact");
        }
        if (Build.VERSION.SDK_INT >= 23) manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, due, alarm);
        else manager.set(AlarmManager.RTC_WAKEUP, due, alarm);
        log(context, task, "schedule", "success=true mode=inexact delivery=unverified");
    }

    static synchronized void sync(Context context, List<Map<String, Object>> tasks) throws Exception {
        JSONArray old = saved(context);
        AlarmManager manager = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        // Clear persisted authorization first: a racing delivery cannot open an old task.
        save(context, new JSONArray());
        for (int i = 0; i < old.length(); i++) {
            JSONObject previous = old.getJSONObject(i);
            manager.cancel(pending(context, previous.getInt("id")));
            log(context, previous, "cancel", "success=true notificationUntouched=true");
        }
        JSONArray wanted = new JSONArray();
        if (preferences(context).getBoolean("enabled", false)) {
            for (Map<String, Object> task : tasks) wanted.put(new JSONObject(task));
        }
        save(context, wanted);
        int failures = 0;
        for (int i = 0; i < wanted.length(); i++) {
            JSONObject task = wanted.getJSONObject(i);
            try { schedule(context, task); }
            catch (Exception error) {
                failures++;
                log(context, task, "schedule", "success=false error=" + error);
            }
        }
        if (failures > 0) throw new IllegalStateException(failures + " native launch attempts could not be scheduled; notifications untouched");
    }

    static synchronized void cancel(Context context, int id) throws Exception {
        JSONArray old = saved(context);
        JSONArray kept = new JSONArray();
        for (int i = 0; i < old.length(); i++) {
            JSONObject task = old.getJSONObject(i);
            if (task.getInt("id") != id) kept.put(task);
        }
        save(context, kept);
        ((AlarmManager) context.getSystemService(Context.ALARM_SERVICE)).cancel(pending(context, id));
    }

    static synchronized void restore(Context context) throws Exception {
        if (!preferences(context).getBoolean("enabled", false)) return;
        JSONArray tasks = saved(context);
        for (int i = 0; i < tasks.length(); i++) schedule(context, tasks.getJSONObject(i));
    }

    static synchronized void deliver(Context context, int id) throws Exception {
        if (!preferences(context).getBoolean("enabled", false)) return;
        JSONArray tasks = saved(context);
        for (int i = 0; i < tasks.length(); i++) {
            JSONObject task = tasks.getJSONObject(i);
            if (task.getInt("id") != id) continue;
            log(context, task, "receive", "received=true");
            long lateness = System.currentTimeMillis() - task.getLong("due");
            if (lateness < 0) {
                log(context, task, "launch", "attempted=false reason=stale_early_alarm");
                return;
            }
            cancel(context, id); // consume once, even when Android blocks the attempt
            if (lateness > 120000) {
                log(context, task, "launch", "attempted=false reason=more_than_two_minutes_late");
                return;
            }
            NotificationManager notifications = (NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
            if (Build.VERSION.SDK_INT >= 24 && !notifications.areNotificationsEnabled()) {
                log(context, task, "launch", "attempted=false reason=notifications_disabled");
                return;
            }
            if (Build.VERSION.SDK_INT >= 26) {
                android.app.NotificationChannel channel = notifications.getNotificationChannel("task_reminders_critical_v2_sound");
                android.app.NotificationChannel silentChannel = notifications.getNotificationChannel("task_reminders_critical_v2_silent");
                if ((channel == null && silentChannel == null)
                        || (channel != null && channel.getImportance() == NotificationManager.IMPORTANCE_NONE)
                        || (channel == null && silentChannel.getImportance() == NotificationManager.IMPORTANCE_NONE)) {
                    log(context, task, "launch", "attempted=false reason=critical_channel_unavailable");
                    return;
                }
            }
            String target = task.getString("target");
            String type = task.getString("type");
            Intent launch;
            if ("app".equals(type) && !target.startsWith("https://") && !target.startsWith("http://")) {
                launch = SmartRemindersPlugin.appIntent(target);
            } else {
                Uri uri = Uri.parse(target);
                if (!"https".equals(uri.getScheme()) && !"http".equals(uri.getScheme())) {
                    log(context, task, "launch", "attempted=false reason=unsupported_target");
                    return;
                }
                launch = new Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            }
            // No full-screen intents, overlays, usage access, or BAL opt-in flags.
            // Android can silently block startActivity; NEVER cancel the separately
            // scheduled high-priority notification, even if this call returns normally.
            try {
                if (launch == null) {
                    log(context, task, "launch", "attempted=false reason=invalid_target");
                } else if (launch.resolveActivity(context.getPackageManager()) == null) {
                    log(context, task, "launch", "attempted=false reason=destination_unavailable");
                } else {
                    context.startActivity(launch);
                    log(context, task, "launch", "attempted=true outcome=unverified notificationUntouched=true");
                }
            } catch (Exception error) {
                log(context, task, "launch", "attempted=true success=false notificationUntouched=true error=" + error);
            }
            return;
        }
    }
}
