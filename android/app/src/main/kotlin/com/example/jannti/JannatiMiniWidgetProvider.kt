package com.example.jannti

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import com.example.jannti.R

class JannatiMiniWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        val prefs = context.getSharedPreferences("JannatiWidgetPrefs", Context.MODE_PRIVATE)
        val flutterPrefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

        val currentIndex = prefs.getInt("current_dhikr_index", 0) % JannatiWidgetProvider.dhikrList.size
        val currentDhikr = JannatiWidgetProvider.dhikrList[currentIndex]

        val count = JannatiWidgetProvider.getSafeDhikrCount(flutterPrefs, prefs, currentDhikr.id)

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_1x1_layout)
            views.setImageViewResource(R.id.img_reward_model_1x1, currentDhikr.iconRes)
            views.setTextViewText(R.id.txt_counter_1x1, JannatiWidgetProvider.toArabicDigits(count))

            // PendingIntent for +1 direct tap from 1x1
            val incrementIntent = Intent(context, JannatiWidgetProvider::class.java).apply {
                action = JannatiWidgetProvider.ACTION_INCREMENT
            }
            val incrementPending = PendingIntent.getBroadcast(
                context, 101, incrementIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.btn_increment_1x1, incrementPending)

            // Open app when clicking model
            val openAppIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("route", "/counter")
            }
            val openAppPending = PendingIntent.getActivity(
                context, 102, openAppIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.img_reward_model_1x1, openAppPending)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == AppWidgetManager.ACTION_APPWIDGET_UPDATE) {
            val appWidgetManager = AppWidgetManager.getInstance(context)
            val thisWidget = ComponentName(context, JannatiMiniWidgetProvider::class.java)
            val ids = appWidgetManager.getAppWidgetIds(thisWidget)
            onUpdate(context, appWidgetManager, ids)
        }
    }
}
