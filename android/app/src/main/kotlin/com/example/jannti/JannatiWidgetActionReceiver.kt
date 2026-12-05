package com.example.jannti

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator

/**
 * Private endpoint for widget button PendingIntents.
 * It is deliberately non-exported; the launcher can invoke the immutable
 * PendingIntents created by our app, while arbitrary apps cannot broadcast
 * these state-changing actions directly.
 */
class JannatiWidgetActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val prefs = context.getSharedPreferences("JannatiWidgetPrefs", Context.MODE_PRIVATE)
        val flutterPrefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

        when (intent.action) {
            JannatiWidgetProvider.ACTION_INCREMENT -> {
                val index = prefs.getInt("current_dhikr_index", 0)
                    .coerceIn(0, JannatiWidgetProvider.dhikrList.lastIndex)
                val dhikr = JannatiWidgetProvider.dhikrList[index]
                val current = JannatiWidgetProvider.getSafeDhikrCount(flutterPrefs, prefs, dhikr.id)
                    .coerceAtLeast(0)
                // Saturate rather than allowing integer overflow to reset the counter.
                val next = if (current == Int.MAX_VALUE) current else current + 1

                prefs.edit().putInt("count_${dhikr.id}", next).apply()
                flutterPrefs.edit()
                    .putLong("flutter.dhikr_count_${dhikr.id}", next.toLong())
                    .apply()
                triggerSoftHaptic(context)
                JannatiWidgetProvider.updateAllWidgets(context)
            }

            JannatiWidgetProvider.ACTION_CYCLE_DHIKR -> {
                val current = prefs.getInt("current_dhikr_index", 0)
                    .coerceIn(0, JannatiWidgetProvider.dhikrList.lastIndex)
                prefs.edit()
                    .putInt("current_dhikr_index", (current + 1) % JannatiWidgetProvider.dhikrList.size)
                    .apply()
                triggerSoftHaptic(context)
                JannatiWidgetProvider.updateAllWidgets(context)
            }

            JannatiWidgetProvider.ACTION_UPDATE_FROM_APP -> {
                JannatiWidgetProvider.updateAllWidgets(context)
            }
        }
    }

    private fun triggerSoftHaptic(context: Context) {
        try {
            val vibrator = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            if (vibrator?.hasVibrator() == true) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator.vibrate(
                        VibrationEffect.createOneShot(25, VibrationEffect.DEFAULT_AMPLITUDE)
                    )
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(25)
                }
            }
        } catch (_: Exception) {
            // Haptics are optional; widget state must remain usable without them.
        }
    }
}
