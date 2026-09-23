package com.example.whattodo.smartreminders;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.ComponentName;
import android.content.Intent;
import android.content.pm.ActivityInfo;
import android.content.pm.ResolveInfo;
import android.content.Context;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.embedding.engine.plugins.activity.ActivityAware;
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.PluginRegistry;

public class SmartRemindersPlugin implements FlutterPlugin, ActivityAware,
        MethodChannel.MethodCallHandler, PluginRegistry.ActivityResultListener {
    private static final int PICK_APP = 4917;
    private Context context;
    private ActivityPluginBinding binding;
    private MethodChannel channel;
    private MethodChannel.Result selection;

    @Override public void onAttachedToEngine(FlutterPluginBinding binding) {
        context = binding.getApplicationContext();
        channel = new MethodChannel(binding.getBinaryMessenger(), "whattodo/smart_reminders");
        channel.setMethodCallHandler(this);
    }

    @Override public void onMethodCall(MethodCall call, MethodChannel.Result result) {
        try {
            switch (call.method) {
                case "pickApp":
                    if (binding == null) throw new IllegalStateException("Open Settings to select an app");
                    if (selection != null) throw new IllegalStateException("App selection already open");
                    selection = result;
                    Intent launcher = new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER);
                    Intent picker = new Intent(Intent.ACTION_PICK_ACTIVITY)
                            .putExtra(Intent.EXTRA_INTENT, launcher)
                            .putExtra(Intent.EXTRA_TITLE, "Choose an app");
                    try {
                        binding.getActivity().startActivityForResult(picker, PICK_APP);
                    } catch (android.content.ActivityNotFoundException unavailable) {
                        showLauncherFallback(launcher);
                    }
                    break;
                case "openApp":
                    if (binding == null) { result.success(false); break; }
                    Intent open = appIntent(call.argument("component"));
                    if (open == null) { result.success(false); break; }
                    binding.getActivity().startActivity(open);
                    result.success(true);
                    break;
                case "getAutoOpen":
                    result.success(CriticalAlarms.preferences(context).getBoolean("enabled", false));
                    break;
                case "getConsent":
                    result.success(CriticalAlarms.preferences(context).getBoolean("consent", false));
                    break;
                case "setAutoOpen":
                    boolean enabled = Boolean.TRUE.equals(call.argument("enabled"));
                    CriticalAlarms.setEnabled(context, enabled);
                    result.success(null);
                    break;
                case "syncCritical":
                    List<Map<String, Object>> tasks = call.argument("tasks");
                    CriticalAlarms.sync(context, tasks == null ? new ArrayList<>() : tasks);
                    result.success(null);
                    break;
                case "cancelCritical":
                    Number id = call.argument("id");
                    if (id != null) CriticalAlarms.cancel(context, id.intValue());
                    result.success(null);
                    break;
                default: result.notImplemented();
            }
        } catch (Exception error) {
            if (selection == result) selection = null;
            result.error("smart_reminder_failed", error.getMessage(), null);
        }
    }

    static Intent appIntent(String flattened) {
        if (flattened == null) return null;
        ComponentName component = ComponentName.unflattenFromString(flattened);
        if (component == null) return null;
        return new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                .setComponent(component).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
    }

    // ACTION_PICK_ACTIVITY is not provided by every OEM. Only launcher activities
    // are queried in this fallback; never enumerate all installed packages.
    @SuppressWarnings("deprecation")
    private void showLauncherFallback(Intent launcher) {
        Activity activity = binding.getActivity();
        List<ResolveInfo> apps = context.getPackageManager().queryIntentActivities(launcher, 0);
        apps.sort((a, b) -> a.loadLabel(context.getPackageManager()).toString()
                .compareToIgnoreCase(b.loadLabel(context.getPackageManager()).toString()));
        String[] labels = new String[apps.size()];
        for (int i = 0; i < apps.size(); i++) labels[i] = apps.get(i).loadLabel(context.getPackageManager())
                + " (" + apps.get(i).activityInfo.packageName + ")";
        new AlertDialog.Builder(activity).setTitle("Choose an app")
                .setItems(labels, (dialog, which) -> {
                    ActivityInfo app = apps.get(which).activityInfo;
                    finishSelection(new ComponentName(app.packageName, app.name));
                })
                .setNegativeButton("Cancel", (dialog, which) -> finishSelection(null))
                .setOnCancelListener(dialog -> finishSelection(null)).show();
    }

    @SuppressWarnings("deprecation")
    private void finishSelection(ComponentName component) {
        MethodChannel.Result result = selection;
        selection = null;
        if (result == null) return;
        if (component == null) { result.success(null); return; }
        try {
            ActivityInfo info = context.getPackageManager().getActivityInfo(component, 0);
            if (!info.exported || !info.enabled) throw new IllegalArgumentException("App cannot be opened");
            Map<String, String> app = new HashMap<>();
            app.put("target", component.flattenToString());
            app.put("label", info.loadLabel(context.getPackageManager()).toString());
            result.success(app);
        } catch (Exception error) {
            result.error("app_unavailable", "This app is unavailable. Please choose another.", null);
        }
    }

    @Override public boolean onActivityResult(int request, int response, Intent data) {
        if (request != PICK_APP) return false;
        finishSelection(response == Activity.RESULT_OK && data != null ? data.getComponent() : null);
        return true;
    }

    @Override public void onAttachedToActivity(ActivityPluginBinding binding) {
        this.binding = binding;
        binding.addActivityResultListener(this);
    }
    @Override public void onDetachedFromActivityForConfigChanges() {
        if (binding != null) binding.removeActivityResultListener(this);
        binding = null;
    }
    @Override public void onReattachedToActivityForConfigChanges(ActivityPluginBinding binding) {
        onAttachedToActivity(binding);
    }
    @Override public void onDetachedFromActivity() {
        onDetachedFromActivityForConfigChanges();
        finishSelection(null);
    }
    @Override public void onDetachedFromEngine(FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
        finishSelection(null);
    }
}
