package com.ahdafi.tracker.ahdafi_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.util.Calendar
import java.util.Locale
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

enum class WidgetVariant {
    MINI_1X1,
    COMPACT_2X1,
    SLIM_4X1,
    FULL_4X2
}

class AhdafiWidgetMini1x1Provider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        AhdafiHomeWidgetProvider.updateWidgetsForVariant(
            context,
            appWidgetManager,
            appWidgetIds,
            WidgetVariant.MINI_1X1
        )
    }
}

class AhdafiWidgetCompact2x1Provider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        AhdafiHomeWidgetProvider.updateWidgetsForVariant(
            context,
            appWidgetManager,
            appWidgetIds,
            WidgetVariant.COMPACT_2X1
        )
    }
}

class AhdafiWidgetSlim4x1Provider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        AhdafiHomeWidgetProvider.updateWidgetsForVariant(
            context,
            appWidgetManager,
            appWidgetIds,
            WidgetVariant.SLIM_4X1
        )
    }
}

class AhdafiHomeWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        updateWidgetsForVariant(
            context,
            appWidgetManager,
            appWidgetIds,
            WidgetVariant.FULL_4X2
        )
    }

    companion object {
        private data class SliceInfo(val color: Int, val pct: Double)

        private data class WidgetSummary(
            val year: String,
            val isEn: Boolean,
            val annualPct: Double,
            val totalGoals: Int,
            val completedGoals: Int,
            val closestText: String,
            val slices: List<SliceInfo>
        )

        private val arToEnCategories = mapOf(
            "الصحي" to "Health & Fitness",
            "الصحي والرياضي" to "Health & Fitness",
            "الاجتماعي" to "Family & Social",
            "العائلي والإجتماعي" to "Family & Social",
            "العائلي والاجتماعي" to "Family & Social",
            "المالي والإستثماري" to "Finance & Investing",
            "المالي والاستثماري" to "Finance & Investing",
            "المالي" to "Finance & Investing",
            "الوظيفي" to "Career & Work",
            "العلمي والعملي" to "Career & Learning",
            "الترفيهي" to "Travel & Leisure",
            "الترفيهي والسفر" to "Travel & Leisure",
            "التطويري الشخصي" to "Personal Growth",
            "الجانب الشرعي" to "Spiritual & Faith",
            "الديني" to "Spiritual & Faith",
            "أهداف عامة" to "General Goals",
            "المنزل والعائلة" to "Home & Family",
            "مشاريع خاصة" to "Side Projects",
            "العطاء والمبادرات" to "Giving & Impact",
            "مجال" to "Category"
        )

        private val enToArCategories = mapOf(
            "Health & Fitness" to "الصحي",
            "Family & Social" to "الاجتماعي",
            "Finance & Investing" to "المالي والإستثماري",
            "Career & Work" to "الوظيفي",
            "Career & Learning" to "العلمي والعملي",
            "Travel & Leisure" to "الترفيهي",
            "Personal Growth" to "التطويري الشخصي",
            "Spiritual & Faith" to "الجانب الشرعي",
            "General Goals" to "أهداف عامة",
            "Home & Family" to "المنزل والعائلة",
            "Side Projects" to "مشاريع خاصة",
            "Giving & Impact" to "العطاء والمبادرات",
            "Category" to "مجال"
        )

        private fun translateCatName(raw: String, isEn: Boolean): String {
            val trimmed = raw.trim()
            return if (isEn) {
                arToEnCategories[trimmed] ?: raw
            } else {
                enToArCategories[trimmed] ?: raw
            }
        }

        fun providerClassForSize(size: String?): Class<out AppWidgetProvider> {
            return when (size?.lowercase(Locale.US)) {
                "1x1" -> AhdafiWidgetMini1x1Provider::class.java
                "2x1" -> AhdafiWidgetCompact2x1Provider::class.java
                "4x1" -> AhdafiWidgetSlim4x1Provider::class.java
                else -> AhdafiHomeWidgetProvider::class.java
            }
        }

        fun updateAllWidgets(context: Context) {
            try {
                val manager = AppWidgetManager.getInstance(context)
                val summary = readSummaryFromPrefs(context)
                val providers = listOf(
                    AhdafiWidgetMini1x1Provider::class.java to WidgetVariant.MINI_1X1,
                    AhdafiWidgetCompact2x1Provider::class.java to WidgetVariant.COMPACT_2X1,
                    AhdafiWidgetSlim4x1Provider::class.java to WidgetVariant.SLIM_4X1,
                    AhdafiHomeWidgetProvider::class.java to WidgetVariant.FULL_4X2
                )
                for ((cls, variant) in providers) {
                    val ids = manager.getAppWidgetIds(ComponentName(context, cls))
                    if (ids != null && ids.isNotEmpty()) {
                        for (id in ids) {
                            updateSingleWidget(context, manager, id, variant, summary)
                        }
                    }
                }
                WearSyncManager.pushSnapshotToWatch(context)
            } catch (_: Throwable) {
            }
        }

        fun updateWidgetsForVariant(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetIds: IntArray,
            variant: WidgetVariant
        ) {
            val summary = readSummaryFromPrefs(context)
            for (widgetId in appWidgetIds) {
                updateSingleWidget(context, appWidgetManager, widgetId, variant, summary)
            }
        }

        private fun updateSingleWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            variant: WidgetVariant,
            summary: WidgetSummary
        ) {
            try {
                val layoutId = when (variant) {
                    WidgetVariant.MINI_1X1 -> R.layout.ahdafi_widget_1x1
                    WidgetVariant.COMPACT_2X1 -> R.layout.ahdafi_widget_2x1
                    WidgetVariant.SLIM_4X1 -> R.layout.ahdafi_widget_4x1
                    WidgetVariant.FULL_4X2 -> R.layout.ahdafi_home_widget
                }
                val views = RemoteViews(context.packageName, layoutId)
                try {
                    views.setInt(
                        R.id.widget_root,
                        "setLayoutDirection",
                        if (summary.isEn) View.LAYOUT_DIRECTION_LTR else View.LAYOUT_DIRECTION_RTL
                    )
                } catch (_: Throwable) {
                }

                val chartBitmap = renderDonutBitmap(summary, variant)
                views.setImageViewBitmap(R.id.widget_pie_image, chartBitmap)

                when (variant) {
                    WidgetVariant.MINI_1X1 -> {
                        // Pure clean 1x1 ring with year & % inside center
                    }
                    WidgetVariant.COMPACT_2X1 -> {
                        views.setTextViewText(
                            R.id.widget_title,
                            if (summary.isEn) "Goals ${summary.year}" else "أهدافي ${summary.year}"
                        )
                        val compactStats = if (summary.totalGoals > 0) {
                            if (summary.isEn) {
                                "✅ ${summary.completedGoals}/${summary.totalGoals} done"
                            } else {
                                "✅ ${summary.completedGoals}/${summary.totalGoals} مكتمل"
                            }
                        } else {
                            if (summary.isEn) "Start goals" else "ابدأ أهدافك"
                        }
                        views.setTextViewText(R.id.widget_stats, compactStats)
                    }
                    WidgetVariant.SLIM_4X1 -> {
                        val slimTitle = if (summary.totalGoals > 0) {
                            if (summary.isEn) {
                                "🎯 Goals ${summary.year} • ${summary.completedGoals}/${summary.totalGoals} completed"
                            } else {
                                "🎯 أهدافي ${summary.year} • المكتمل ${summary.completedGoals} من ${summary.totalGoals}"
                            }
                        } else {
                            if (summary.isEn) {
                                "🎯 Annual Goals • ${summary.year}"
                            } else {
                                "🎯 أهدافي السنوية • ${summary.year}"
                            }
                        }
                        views.setTextViewText(R.id.widget_title, slimTitle)
                        views.setTextViewText(R.id.widget_closest, summary.closestText)
                    }
                    WidgetVariant.FULL_4X2 -> {
                        views.setTextViewText(
                            R.id.widget_title,
                            if (summary.isEn) {
                                "🎯 Annual Goals • ${summary.year}"
                            } else {
                                "🎯 أهدافي السنوية • ${summary.year}"
                            }
                        )
                        val statsText = if (summary.totalGoals > 0) {
                            if (summary.isEn) {
                                "✅ Completed: ${summary.completedGoals} of ${summary.totalGoals} goals"
                            } else {
                                "✅ المكتمل: ${summary.completedGoals} من ${summary.totalGoals} هدف"
                            }
                        } else {
                            if (summary.isEn) "Start adding your annual goals" else "ابدأ بإضافة أهداف سنتك"
                        }
                        views.setTextViewText(R.id.widget_stats, statsText)
                        views.setTextViewText(R.id.widget_closest, summary.closestText)
                    }
                }

                val launchIntent = Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                }
                val pendingIntent = PendingIntent.getActivity(
                    context,
                    appWidgetId,
                    launchIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)

                appWidgetManager.updateAppWidget(appWidgetId, views)
            } catch (_: Throwable) {
            }
        }

        private fun readSummaryFromPrefs(context: Context): WidgetSummary {
            val defaultYear = Calendar.getInstance().get(Calendar.YEAR).toString()
            val fallbackIsEn = Locale.getDefault().language == "en"
            try {
                val prefs = context.getSharedPreferences(
                    "FlutterSharedPreferences",
                    Context.MODE_PRIVATE
                )
                val raw = prefs.getString("flutter.ahdafi_local_db_v1", null)
                    ?: prefs.getString("flutter.ahdafi_local_db_mirror_v1", null)

                if (raw.isNullOrBlank()) {
                    return WidgetSummary(
                        year = defaultYear,
                        isEn = fallbackIsEn,
                        annualPct = 0.0,
                        totalGoals = 0,
                        completedGoals = 0,
                        closestText = if (fallbackIsEn) {
                            "Tap to open the app and set your goals"
                        } else {
                            "اضغط لفتح التطبيق وإعداد أهدافك"
                        },
                        slices = emptyList()
                    )
                }

                val root = JSONObject(raw)
                val isEn = root.optString("languageCode", "ar").trim().lowercase(Locale.US) == "en"
                val activeYear = root.optString("activeYear", defaultYear)
                val capAt100 = root.optBoolean("capAt100", false)
                val yearsArr = root.optJSONArray("years")

                var chosenYearObj: JSONObject? = null
                if (yearsArr != null && yearsArr.length() > 0) {
                    for (i in 0 until yearsArr.length()) {
                        val yObj = yearsArr.optJSONObject(i)
                        if (yObj != null && yObj.optString("year") == activeYear) {
                            chosenYearObj = yObj
                            break
                        }
                    }
                    if (chosenYearObj == null) {
                        chosenYearObj = yearsArr.optJSONObject(0)
                    }
                }

                if (chosenYearObj == null) {
                    return WidgetSummary(
                        year = activeYear,
                        isEn = isEn,
                        annualPct = 0.0,
                        totalGoals = 0,
                        completedGoals = 0,
                        closestText = if (isEn) {
                            "Tap to add your $activeYear goals"
                        } else {
                            "اضغط لإضافة أهدافك لسنة $activeYear"
                        },
                        slices = emptyList()
                    )
                }

                val catsArr = chosenYearObj.optJSONArray("categories")
                val slices = mutableListOf<SliceInfo>()
                val activeCatPcts = mutableListOf<Double>()
                var totalGoals = 0
                var completedGoals = 0
                var bestClosestTitle: String? = null
                var bestClosestPct = -1.0
                var topCatName: String? = null
                var topCatPct = -9999.0

                if (catsArr != null) {
                    for (i in 0 until catsArr.length()) {
                        val cat = catsArr.optJSONObject(i) ?: continue
                        val catName = translateCatName(cat.optString("name", "مجال"), isEn)
                        val colorLong = cat.optLong("colorValue", 0xFF14B8A6L)
                        val colorInt = colorLong.toInt()
                        val goalsArr = cat.optJSONArray("goals")

                        var goalSum = 0.0
                        val gCount = goalsArr?.length() ?: 0
                        if (goalsArr != null && gCount > 0) {
                            var activeGoalCount = 0
                            for (j in 0 until gCount) {
                                val g = goalsArr.optJSONObject(j) ?: continue
                                if (g.optBoolean("isPaused", false)) continue
                                activeGoalCount++
                                totalGoals++
                                val cur = g.optDouble("current", 0.0)
                                val tgt = g.optDouble("target", 1.0)
                                val st = g.optDouble("startValue", 120.0)
                                val mode = g.optString("mode", "normal")

                                val rawPct = when (mode) {
                                    "excelReverse", "excel_reverse" ->
                                        if (tgt != 0.0) ((tgt - cur) / tgt) * 100.0 else 0.0
                                    "reverse" -> {
                                        val denom = st - tgt
                                        if (denom == 0.0) 100.0 else ((st - cur) / denom) * 100.0
                                    }
                                    else -> if (tgt > 0.0) (cur / tgt) * 100.0 else 0.0
                                }

                                if (rawPct >= 100.0) {
                                    completedGoals++
                                } else if (rawPct >= 65.0 && rawPct > bestClosestPct) {
                                    bestClosestPct = rawPct
                                    bestClosestTitle = g.optString("title", "")
                                }

                                val effPct = if (capAt100) {
                                    min(100.0, max(0.0, rawPct))
                                } else {
                                    rawPct
                                }
                                goalSum += effPct
                            }
                            if (activeGoalCount > 0) {
                                val catPct = goalSum / activeGoalCount
                                activeCatPcts.add(catPct)
                                slices.add(SliceInfo(colorInt, catPct))
                                if (catPct > topCatPct) {
                                    topCatPct = catPct
                                    topCatName = catName
                                }
                            } else {
                                slices.add(SliceInfo(colorInt, 0.0))
                            }
                        } else {
                            slices.add(SliceInfo(colorInt, 0.0))
                        }
                    }
                }

                val annualPct = if (activeCatPcts.isNotEmpty()) {
                    activeCatPcts.sum() / activeCatPcts.size
                } else {
                    0.0
                }

                val subLine = when {
                    !bestClosestTitle.isNullOrBlank() ->
                        if (isEn) {
                            "🔥 Almost done: $bestClosestTitle (${bestClosestPct.roundToInt()}%)"
                        } else {
                            "🔥 قربت تختم: $bestClosestTitle (${bestClosestPct.roundToInt()}%)"
                        }
                    !topCatName.isNullOrBlank() ->
                        if (isEn) {
                            "⭐ Top category: $topCatName (${topCatPct.roundToInt()}%)"
                        } else {
                            "⭐ الأعلى إنجازاً: $topCatName (${topCatPct.roundToInt()}%)"
                        }
                    else -> if (isEn) "Tap to update today's progress" else "اضغط لتحديث أرقام أهدافك اليوم"
                }

                return WidgetSummary(
                    year = chosenYearObj.optString("year", activeYear),
                    isEn = isEn,
                    annualPct = annualPct,
                    totalGoals = totalGoals,
                    completedGoals = completedGoals,
                    closestText = subLine,
                    slices = slices
                )
            } catch (_: Throwable) {
                return WidgetSummary(
                    year = defaultYear,
                    isEn = fallbackIsEn,
                    annualPct = 0.0,
                    totalGoals = 0,
                    completedGoals = 0,
                    closestText = if (fallbackIsEn) {
                        "Tap to open Annual Goals"
                    } else {
                        "اضغط لفتح أهدافك السنوية"
                    },
                    slices = emptyList()
                )
            }
        }

        private fun formatCleanPct(pct: Double, compact: Boolean): String {
            val rounded1 = (pct * 10.0).roundToInt() / 10.0
            if (compact || abs(rounded1) >= 100.0 || abs(rounded1 - rounded1.roundToInt()) < 0.05) {
                return "${rounded1.roundToInt()}%"
            }
            return String.format(Locale.US, "%.1f%%", rounded1)
        }

        private fun renderDonutBitmap(summary: WidgetSummary, variant: WidgetVariant): Bitmap {
            val isFull = variant == WidgetVariant.FULL_4X2
            val isMini = variant == WidgetVariant.MINI_1X1
            val sizePx = if (isFull) 260 else 220
            val strokeW = if (isFull) 36f else 28f
            val bmp = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            val pad = strokeW / 2f + 8f
            val oval = RectF(pad, pad, sizePx - pad, sizePx - pad)

            val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = strokeW
                color = Color.parseColor("#26FFFFFF")
            }
            canvas.drawArc(oval, 0f, 360f, false, trackPaint)

            if (summary.slices.isNotEmpty()) {
                val weights = summary.slices.map {
                    it.pct.coerceIn(0.0, 120.0).coerceAtLeast(20.0)
                }
                val totalW = weights.sum().takeIf { it > 0.0 } ?: 1.0
                val gapDeg = if (summary.slices.size > 1) 3.0f else 0f
                var startDeg = -90f

                val slicePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    style = Paint.Style.STROKE
                    strokeWidth = strokeW
                    strokeCap = Paint.Cap.BUTT
                }

                for (i in summary.slices.indices) {
                    val fullSweep = ((weights[i] / totalW) * 360.0).toFloat()
                    val drawSweep = max(2.0f, fullSweep - gapDeg)
                    slicePaint.color = summary.slices[i].color
                    canvas.drawArc(oval, startDeg + gapDeg / 2f, drawSweep, false, slicePaint)
                    startDeg += fullSweep
                }
            }

            if (isMini) {
                val yearPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Color.parseColor("#94A3B8")
                    textAlign = Paint.Align.CENTER
                    textSize = 22f
                    typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                }
                canvas.drawText(summary.year, sizePx / 2f, sizePx / 2f - 20f, yearPaint)

                val pctPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Color.WHITE
                    textAlign = Paint.Align.CENTER
                    textSize = 42f
                    typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                }
                val pctStr = formatCleanPct(summary.annualPct, compact = false)
                canvas.drawText(pctStr, sizePx / 2f, sizePx / 2f + 22f, pctPaint)
            } else {
                val pctPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Color.WHITE
                    textAlign = Paint.Align.CENTER
                    textSize = if (isFull) 44f else 42f
                    typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                }
                val pctStr = formatCleanPct(summary.annualPct, compact = !isFull)
                canvas.drawText(pctStr, sizePx / 2f, sizePx / 2f + 15f, pctPaint)
            }

            return bmp
        }
    }
}
