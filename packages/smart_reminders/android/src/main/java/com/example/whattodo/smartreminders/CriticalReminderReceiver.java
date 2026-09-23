package com.example.whattodo.smartreminders;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.util.Log;

public class CriticalReminderReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context context, Intent intent) {
        try {
            CriticalAlarms.deliver(context, intent.getIntExtra("id", -1));
        } catch (Exception error) {
            Log.i("WhatToDo", "Critical launch unavailable; notification remains available", error);
        }
    }
}
