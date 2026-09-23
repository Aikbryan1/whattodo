package com.example.whattodo.smartreminders;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.util.Log;

public class RestoreCriticalRemindersReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context context, Intent intent) {
        try {
            CriticalAlarms.restore(context);
        } catch (Exception error) {
            Log.w("WhatToDo", "Could not restore optional critical launches", error);
        }
    }
}
