package com.example.jannti

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.widget.RemoteViews
import com.example.jannti.R

data class WidgetDhikrItem(
    val id: String,
    val text: String,
    val rewardLabel: String,
    val iconRes: Int
)

class JannatiWidgetProvider : AppWidgetProvider() {

    companion object {
        const val ACTION_INCREMENT = "com.example.jannti.ACTION_INCREMENT_DHIKR"
        const val ACTION_CYCLE_DHIKR = "com.example.jannti.ACTION_CYCLE_DHIKR"
        const val ACTION_UPDATE_FROM_APP = "com.example.jannti.ACTION_UPDATE_FROM_APP"

        private const val PREFS_NAME = "JannatiWidgetPrefs"
        private const val FLUTTER_PREFS = "FlutterSharedPreferences"
        private const val KEY_DHIKR_INDEX = "current_dhikr_index"
        private const val KEY_TOTAL_HARVEST = "total_harvest_count"

        val dhikrList = listOf(
            WidgetDhikrItem(
                id = "tasbih_kamil",
                text = "سُبْحَانَ اللهِ وَبِحَمْدِهِ",
                rewardLabel = "🌴 نخلة في الجنة لكل تسبيحة",
                iconRes = R.drawable.widget_model_palm
            ),
            WidgetDhikrItem(
                id = "baqiyat",
                text = "سُبْحَانَ اللهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَهَ إِلَّا اللهُ، وَاللهُ أَكْبَرُ",
                rewardLabel = "🌳 شجرة في الجنة في رياضك",
                iconRes = R.drawable.widget_model_tree
            ),
            WidgetDhikrItem(
                id = "hawqala",
                text = "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللهِ",
                rewardLabel = "💎 كنز من كنوز الجنة",
                iconRes = R.drawable.widget_model_treasure
            ),
            WidgetDhikrItem(
                id = "salah_nabi",
                text = "اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ",
                rewardLabel = "🌳 شجرة في الجنة وعشر درجات",
                iconRes = R.drawable.widget_model_tree
            ),
            WidgetDhikrItem(
                id = "istighfar",
                text = "أَسْتَغْفِرُ اللهَ الْعَظِيمَ وَأَتُوبُ إِلَيْهِ",
                rewardLabel = "💎 كنز ومغفرة وتفريج كرب",
                iconRes = R.drawable.widget_model_treasure
            ),
            WidgetDhikrItem(
                id = "surah_ikhlas",
                text = "قُلْ هُوَ اللَّهُ أَحَدٌ (سورة الإخلاص)",
                rewardLabel = "🏰 قصر في الجنة عند الختام",
                iconRes = R.drawable.widget_model_palace
            )
        )

        fun updateAllWidgets(context: Context) {
            val appWidgetManager = AppWidgetManager.getInstance(context)
            // 1. Update 3x2 Full Interactive Garden Widgets
            val counterComponent = ComponentName(context, JannatiWidgetProvider::class.java)
            val counterIds = appWidgetManager.getAppWidgetIds(counterComponent)
            if (counterIds.isNotEmpty()) {
                JannatiWidgetProvider().onUpdate(context, appWidgetManager, counterIds)
            }

            // 2. Update 1x1 Mini Tasbeeh Widgets
            val miniComponent = ComponentName(context, JannatiMiniWidgetProvider::class.java)
            val miniIds = appWidgetManager.getAppWidgetIds(miniComponent)
            if (miniIds.isNotEmpty()) {
                JannatiMiniWidgetProvider().onUpdate(context, appWidgetManager, miniIds)
            }
        }

        fun toArabicDigits(number: Int): String {
            val digits = mapOf(
                '0' to '٠', '1' to '١', '2' to '٢', '3' to '٣', '4' to '٤',
                '5' to '٥', '6' to '٦', '7' to '٧', '8' to '٨', '9' to '٩'
            )
            return number.toString().map { digits[it] ?: it }.joinToString("")
        }

        fun getSafeDhikrCount(flutterPrefs: android.content.SharedPreferences, prefs: android.content.SharedPreferences, dhikrId: String): Int {
            val flutterKey = "flutter.dhikr_count_$dhikrId"
            return try {
                flutterPrefs.getLong(flutterKey, 0L).toInt()
            } catch (_: Exception) {
                try {
                    flutterPrefs.getInt(flutterKey, 0)
                } catch (_: Exception) {
                    prefs.getInt("count_$dhikrId", 0)
                }
            }
        }
    }

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val flutterPrefs = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)

        val currentIndex = prefs.getInt(KEY_DHIKR_INDEX, 0) % dhikrList.size
        val currentDhikr = dhikrList[currentIndex]

        // Safely read count from flutter prefs or widget prefs
        val count = getSafeDhikrCount(flutterPrefs, prefs, currentDhikr.id)
        val totalHarvest = prefs.getInt(KEY_TOTAL_HARVEST, count)

        for (appWidgetId in appWidgetIds) {
            val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
            val minWidth = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)

            if (minWidth in 1..99) {
                // 1x1 Mini Widget Layout
                val views = RemoteViews(context.packageName, R.layout.widget_1x1_layout)
                views.setImageViewResource(R.id.img_reward_model_1x1, currentDhikr.iconRes)
                views.setTextViewText(R.id.txt_counter_1x1, toArabicDigits(count))

                // PendingIntent for +1 direct tap
                val incrementIntent = Intent(context, JannatiWidgetProvider::class.java).apply {
                    action = ACTION_INCREMENT
                }
                val incrementPending = PendingIntent.getBroadcast(
                    context, 101, incrementIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                views.setOnClickPendingIntent(R.id.btn_increment_1x1, incrementPending)

                // Open App on model click
                views.setOnClickPendingIntent(R.id.img_reward_model_1x1, getOpenAppIntent(context))

                appWidgetManager.updateAppWidget(appWidgetId, views)
            } else {
                // Interactive 2x2 / 3x2 Full Widget Layout
                val views = RemoteViews(context.packageName, R.layout.widget_counter_layout)
                views.setTextViewText(R.id.txt_dhikr_title, currentDhikr.text)
                views.setTextViewText(R.id.txt_counter_number, toArabicDigits(count))
                views.setTextViewText(R.id.txt_rewards_count, "${toArabicDigits(count)} ${currentDhikr.rewardLabel}")
                views.setImageViewResource(R.id.img_reward_model, currentDhikr.iconRes)

                // 1. Direct Increment Button (Stay on Home Screen!)
                val incrementIntent = Intent(context, JannatiWidgetProvider::class.java).apply {
                    action = ACTION_INCREMENT
                }
                val incrementPending = PendingIntent.getBroadcast(
                    context, 201, incrementIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                views.setOnClickPendingIntent(R.id.btn_increment, incrementPending)

                // 2. Cycle Dhikr Button (Switch Dhikr & Associated Model on Home Screen!)
                val cycleIntent = Intent(context, JannatiWidgetProvider::class.java).apply {
                    action = ACTION_CYCLE_DHIKR
                }
                val cyclePending = PendingIntent.getBroadcast(
                    context, 202, cycleIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                views.setOnClickPendingIntent(R.id.btn_cycle_dhikr, cyclePending)

                // 3. Open App / Garden 3D Screen Button
                val openAppPending = getOpenAppIntent(context)
                views.setOnClickPendingIntent(R.id.btn_open_app, openAppPending)
                views.setOnClickPendingIntent(R.id.brand_container, openAppPending)
                views.setOnClickPendingIntent(R.id.img_reward_model, openAppPending)

                appWidgetManager.updateAppWidget(appWidgetId, views)
            }
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)

        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val flutterPrefs = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)

        when (intent.action) {
            ACTION_INCREMENT -> {
                val currentIndex = prefs.getInt(KEY_DHIKR_INDEX, 0) % dhikrList.size
                val currentDhikr = dhikrList[currentIndex]

                val currentCount = getSafeDhikrCount(flutterPrefs, prefs, currentDhikr.id)
                val newCount = currentCount + 1

                // Save to widget prefs
                prefs.edit().putInt("count_${currentDhikr.id}", newCount).apply()

                // Save to Flutter shared prefs as Long (standard FlutterSharedPreferences format)
                val flutterKey = "flutter.dhikr_count_${currentDhikr.id}"
                try {
                    flutterPrefs.edit().putLong(flutterKey, newCount.toLong()).apply()
                } catch (_: Exception) {
                    try {
                        flutterPrefs.edit().putInt(flutterKey, newCount).apply()
                    } catch (_: Exception) {}
                }

                // Soft haptic feedback on tap
                triggerSoftHaptic(context)

                // Instantly update widget
                updateAllWidgets(context)
            }

            ACTION_CYCLE_DHIKR -> {
                val currentIndex = prefs.getInt(KEY_DHIKR_INDEX, 0)
                val nextIndex = (currentIndex + 1) % dhikrList.size
                prefs.edit().putInt(KEY_DHIKR_INDEX, nextIndex).apply()

                triggerSoftHaptic(context)
                updateAllWidgets(context)
            }

            ACTION_UPDATE_FROM_APP -> {
                updateAllWidgets(context)
            }
        }
    }

    private fun getOpenAppIntent(context: Context): PendingIntent {
        val launchIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("route", "/counter")
        }
        return PendingIntent.getActivity(
            context, 301, launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun triggerSoftHaptic(context: Context) {
        try {
            val vibrator = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            if (vibrator != null && vibrator.hasVibrator()) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator.vibrate(VibrationEffect.createOneShot(25, VibrationEffect.DEFAULT_AMPLITUDE))
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(25)
                }
            }
        } catch (_: Exception) {}
    }
}
