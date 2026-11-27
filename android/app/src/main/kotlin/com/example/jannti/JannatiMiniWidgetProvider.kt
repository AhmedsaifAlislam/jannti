package com.example.jannti

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle

class JannatiMiniWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        val prefs = context.getSharedPreferences("JannatiWidgetPrefs", Context.MODE_PRIVATE)
        val flutterPrefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

        val currentIndex = prefs.getInt("current_dhikr_index", 0) % JannatiWidgetProvider.dhikrList.size
        val currentDhikr = JannatiWidgetProvider.dhikrList[currentIndex]
        val count = JannatiWidgetProvider.getSafeDhikrCount(flutterPrefs, prefs, currentDhikr.id)

        for (appWidgetId in appWidgetIds) {
            val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
            // Use responsive views so even if stretched from 1x1, it adapts seamlessly
            val views = JannatiWidgetProvider.buildResponsiveViews(context, currentDhikr, count, options)
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        val prefs = context.getSharedPreferences("JannatiWidgetPrefs", Context.MODE_PRIVATE)
        val flutterPrefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

        val currentIndex = prefs.getInt("current_dhikr_index", 0) % JannatiWidgetProvider.dhikrList.size
        val currentDhikr = JannatiWidgetProvider.dhikrList[currentIndex]
        val count = JannatiWidgetProvider.getSafeDhikrCount(flutterPrefs, prefs, currentDhikr.id)

        val views = JannatiWidgetProvider.buildResponsiveViews(context, currentDhikr, count, newOptions)
        appWidgetManager.updateAppWidget(appWidgetId, views)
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
