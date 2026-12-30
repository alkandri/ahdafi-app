package com.ahdafi.tracker.ahdafi_app

import android.content.Context
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

object WearSyncManager {
    const val PATH_SNAPSHOT_DATA = "/ahdafi/watch_snapshot_v1"
    const val PATH_PUSH_SNAPSHOT_MSG = "/ahdafi/push_snapshot"
    const val PATH_REQUEST_SYNC_MSG = "/ahdafi/request_sync"
    const val PATH_STEP_GOAL_MSG = "/ahdafi/step_goal"

    private val executor = Executors.newSingleThreadExecutor()

    @Volatile
    var onWatchUpdatedPhoneDb: (() -> Unit)? = null

    private val arToEnCategories = mapOf(
        "الصحي" to "Health",
        "الصحي والرياضي" to "Health",
        "الاجتماعي" to "Social",
        "العائلي والإجتماعي" to "Family",
        "العائلي والاجتماعي" to "Family",
        "المالي والإستثماري" to "Finance",
        "المالي والاستثماري" to "Finance",
        "المالي" to "Finance",
        "الوظيفي" to "Career",
        "العلمي والعملي" to "Career",
        "الترفيهي" to "Leisure",
        "الترفيهي والسفر" to "Travel",
        "التطويري الشخصي" to "Growth",
        "الجانب الشرعي" to "Spiritual",
        "الديني" to "Spiritual",
        "أهداف عامة" to "General",
        "المنزل والعائلة" to "Family",
        "مشاريع خاصة" to "Projects",
        "العطاء والمبادرات" to "Giving",
        "مجال" to "Category"
    )

    private val enToArCategories = mapOf(
        "Health & Fitness" to "الصحي",
        "Family & Social" to "الاجتماعي",
        "Finance & Investing" to "المالي",
        "Career & Work" to "الوظيفي",
        "Career & Learning" to "العلمي",
        "Travel & Leisure" to "الترفيهي",
        "Personal Growth" to "التطويري",
        "Spiritual & Faith" to "الشرعي",
        "General Goals" to "عامة",
        "Home & Family" to "العائلة",
        "Side Projects" to "مشاريع",
        "Giving & Impact" to "العطاء",
        "Category" to "مجال"
    )

    private val arToEnUnits = mapOf(
        "كجم" to "kg",
        "كتاب" to "books",
        "د.ك" to "KD",
        "شهر" to "mo",
        "يوم" to "days",
        "ساعة" to "hrs",
        "تمرين" to "sessions",
        "دورة" to "courses",
        "ختمة" to "completions"
    )

    private fun translateCat(raw: String, isEn: Boolean): String {
        val trimmed = raw.trim()
        return if (isEn) {
            arToEnCategories[trimmed] ?: trimmed
        } else {
            enToArCategories[trimmed] ?: trimmed
        }
    }

    private fun translateUnit(raw: String, isEn: Boolean): String {
        val trimmed = raw.trim()
        if (!isEn) return trimmed
        return arToEnUnits[trimmed] ?: trimmed
    }

    private fun formatNum(v: Double, isDecimal: Boolean): String {
        if (!isDecimal && abs(v - v.roundToInt()) < 0.005) {
            return v.roundToInt().toString()
        }
        val r1 = (v * 10.0).roundToInt() / 10.0
        if (abs(v - r1) < 0.005) {
            return String.format(Locale.US, "%.1f", r1)
        }
        return String.format(Locale.US, "%.2f", v)
    }

    fun pushSnapshotToWatch(context: Context) {
        val appCtx = context.applicationContext
        executor.execute {
            try {
                val payload = buildWatchSnapshotJson(appCtx)
                val putReq = PutDataMapRequest.create(PATH_SNAPSHOT_DATA).apply {
                    dataMap.putString("payload", payload)
                    dataMap.putLong("ts", System.currentTimeMillis())
                }.asPutDataRequest().setUrgent()

                Wearable.getDataClient(appCtx).putDataItem(putReq)

                val bytes = payload.toByteArray(Charsets.UTF_8)
                Wearable.getNodeClient(appCtx).connectedNodes.addOnSuccessListener { nodes ->
                    for (node in nodes) {
                        Wearable.getMessageClient(appCtx)
                            .sendMessage(node.id, PATH_PUSH_SNAPSHOT_MSG, bytes)
                    }
                }
            } catch (_: Throwable) {
                // Safe no-op on devices without Google Play Wearable services
            }
        }
    }

    fun applyWatchGoalStep(context: Context, stepJson: String) {
        val appCtx = context.applicationContext
        executor.execute {
            try {
                val cmd = JSONObject(stepJson)
                val targetYear = cmd.optString("year", "")
                val catId = cmd.optString("categoryId", "")
                val goalId = cmd.optString("goalId", "")
                val delta = cmd.optDouble("delta", 0.0)
                if (goalId.isBlank() || delta == 0.0) return@execute

                val prefs = appCtx.getSharedPreferences(
                    "FlutterSharedPreferences",
                    Context.MODE_PRIVATE
                )
                val primaryKey = "flutter.ahdafi_local_db_v1"
                val mirrorKey = "flutter.ahdafi_local_db_mirror_v1"
                val raw = prefs.getString(primaryKey, null)
                    ?: prefs.getString(mirrorKey, null)
                    ?: return@execute

                val root = JSONObject(raw)
                val isEn = root.optString("languageCode", "ar").trim().lowercase(Locale.US) == "en"
                val activeYear = if (targetYear.isNotBlank()) targetYear else root.optString("activeYear", "")
                val yearsArr = root.optJSONArray("years") ?: return@execute

                var updated = false
                val isoFmt = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply {
                    timeZone = TimeZone.getTimeZone("UTC")
                }
                val nowIso = isoFmt.format(Date())

                for (yi in 0 until yearsArr.length()) {
                    val yObj = yearsArr.optJSONObject(yi) ?: continue
                    if (activeYear.isNotBlank() && yObj.optString("year") != activeYear) continue
                    val catsArr = yObj.optJSONArray("categories") ?: continue
                    for (ci in 0 until catsArr.length()) {
                        val cObj = catsArr.optJSONObject(ci) ?: continue
                        if (catId.isNotBlank() && cObj.optString("id") != catId) continue
                        val goalsArr = cObj.optJSONArray("goals") ?: continue
                        for (gi in 0 until goalsArr.length()) {
                            val gObj = goalsArr.optJSONObject(gi) ?: continue
                            if (gObj.optString("id") == goalId) {
                                val oldVal = gObj.optDouble("current", 0.0)
                                val nextVal = max(0.0, ((oldVal + delta) * 100.0).roundToInt() / 100.0)
                                if (abs(nextVal - oldVal) < 0.0001) return@execute

                                gObj.put("current", nextVal)
                                gObj.put("updatedAtIso", nowIso)

                                val histArr = gObj.optJSONArray("history") ?: JSONArray().also {
                                    gObj.put("history", it)
                                }
                                if (histArr.length() == 0) {
                                    histArr.put(JSONObject().apply {
                                        put("id", "h_${System.currentTimeMillis() - 1}")
                                        put("timestampIso", nowIso)
                                        put("value", oldVal)
                                        put("delta", 0.0)
                                        put("note", "")
                                    })
                                }
                                histArr.put(JSONObject().apply {
                                    put("id", "h_${System.currentTimeMillis()}")
                                    put("timestampIso", nowIso)
                                    put("value", nextVal)
                                    put("delta", ((nextVal - oldVal) * 100.0).roundToInt() / 100.0)
                                    put("note", if (isEn) "⌚ Watch update" else "⌚ تحديث من الساعة")
                                })
                                updated = true
                                break
                            }
                        }
                        if (updated) break
                    }
                    if (updated) break
                }

                if (updated) {
                    val updatedStr = root.toString()
                    val editor = prefs.edit().putString(primaryKey, updatedStr)
                    if (prefs.contains(mirrorKey)) {
                        editor.putString(mirrorKey, updatedStr)
                    }
                    editor.apply()

                    // Update all 4 phone Home Screen Widgets + push updated snapshot back to Watch
                    AhdafiHomeWidgetProvider.updateAllWidgets(appCtx)
                    onWatchUpdatedPhoneDb?.invoke()
                }
            } catch (_: Throwable) {
            }
        }
    }

    fun buildWatchSnapshotJson(context: Context): String {
        val defaultYear = Calendar.getInstance().get(Calendar.YEAR).toString()
        val fallbackIsEn = Locale.getDefault().language == "en"

        val out = JSONObject()
        try {
            val prefs = context.getSharedPreferences(
                "FlutterSharedPreferences",
                Context.MODE_PRIVATE
            )
            val raw = prefs.getString("flutter.ahdafi_local_db_v1", null)
                ?: prefs.getString("flutter.ahdafi_local_db_mirror_v1", null)

            if (raw.isNullOrBlank()) {
                out.put("year", defaultYear)
                out.put("isEn", fallbackIsEn)
                out.put("hideNumbers", false)
                out.put("annualPct", 0.0)
                out.put("totalGoals", 0)
                out.put("completedGoals", 0)
                out.put("closestTitle", "")
                out.put("closestPct", 0)
                out.put("categories", JSONArray())
                return out.toString()
            }

            val root = JSONObject(raw)
            val isEn = root.optString("languageCode", "ar").trim().lowercase(Locale.US) == "en"
            val activeYear = root.optString("activeYear", defaultYear)
            val capAt100 = root.optBoolean("capAt100", true)
            val hideNumbers = root.optBoolean("privacyHideNumbers", false)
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

            val outCats = JSONArray()
            val activeCatPcts = mutableListOf<Double>()
            var totalGoals = 0
            var completedGoals = 0
            var bestClosestTitle = ""
            var bestClosestPct = -1.0

            val catsArr = chosenYearObj?.optJSONArray("categories")
            if (catsArr != null) {
                for (i in 0 until catsArr.length()) {
                    val cat = catsArr.optJSONObject(i) ?: continue
                    val catId = cat.optString("id", "cat_$i")
                    val rawCatName = cat.optString("name", "مجال")
                    val dispCatName = translateCat(rawCatName, isEn)
                    val colorInt = cat.optLong("colorValue", 0xFF14B8A6L).toInt()
                    val goalsArr = cat.optJSONArray("goals")

                    val outGoals = JSONArray()
                    var goalSum = 0.0
                    var catActiveCount = 0
                    var catDoneCount = 0

                    if (goalsArr != null) {
                        for (j in 0 until goalsArr.length()) {
                            val g = goalsArr.optJSONObject(j) ?: continue
                            if (g.optBoolean("isPaused", false)) continue
                            catActiveCount++
                            totalGoals++

                            val gId = g.optString("id", "g_${i}_$j")
                            val title = g.optString("title", "")
                            val cur = g.optDouble("current", 0.0)
                            val tgt = g.optDouble("target", 1.0)
                            val st = g.optDouble("startValue", 120.0)
                            val isDec = g.optBoolean("isDecimal", false)
                            val mode = g.optString("mode", "normal")
                            val isReverse = mode == "reverse" || mode == "excelReverse" || mode == "excel_reverse"
                            val rawUnit = g.optString("unit", if (isReverse) "كجم" else "")
                            val dispUnit = translateUnit(rawUnit, isEn)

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
                                catDoneCount++
                            } else if (rawPct >= 65.0 && rawPct > bestClosestPct) {
                                bestClosestPct = rawPct
                                bestClosestTitle = title
                            }

                            val effPct = if (capAt100) min(100.0, max(0.0, rawPct)) else rawPct
                            goalSum += effPct

                            val displayVal = if (hideNumbers) {
                                if (dispUnit.isNotBlank()) "•••• $dispUnit" else "••••"
                            } else if (isReverse) {
                                val u = if (dispUnit.isNotBlank()) " $dispUnit" else ""
                                "${formatNum(cur, true)} → ${formatNum(tgt, true)}$u"
                            } else {
                                val u = if (dispUnit.isNotBlank()) " $dispUnit" else ""
                                "${formatNum(cur, isDec)} / ${formatNum(tgt, isDec)}$u"
                            }

                            val primaryDelta: Double
                            val primaryLabel: String
                            val secondaryDelta: Double
                            val secondaryLabel: String

                            if (isReverse) {
                                val step = if (isDec) 0.1 else 1.0
                                val stepStr = if (isDec) "0.1" else "1"
                                val uShort = if (dispUnit.isNotBlank()) " $dispUnit" else ""
                                primaryDelta = -step
                                primaryLabel = "-$stepStr$uShort"
                                secondaryDelta = step
                                secondaryLabel = "+$stepStr"
                            } else {
                                val step = when {
                                    tgt >= 2000.0 -> 100.0
                                    tgt >= 300.0 -> 10.0
                                    isDec -> 0.1
                                    else -> 1.0
                                }
                                val stepStr = formatNum(step, isDec)
                                primaryDelta = step
                                primaryLabel = "+$stepStr"
                                secondaryDelta = -step
                                secondaryLabel = "-$stepStr"
                            }

                            outGoals.put(JSONObject().apply {
                                put("id", gId)
                                put("title", title)
                                put("pct", ((effPct * 10.0).roundToInt() / 10.0))
                                put("rawPct", ((rawPct * 10.0).roundToInt() / 10.0))
                                put("displayValue", displayVal)
                                put("primaryDelta", primaryDelta)
                                put("primaryLabel", primaryLabel)
                                put("secondaryDelta", secondaryDelta)
                                put("secondaryLabel", secondaryLabel)
                            })
                        }
                    }

                    val catPct = if (catActiveCount > 0) goalSum / catActiveCount else 0.0
                    if (catActiveCount > 0) {
                        activeCatPcts.add(catPct)
                    }

                    outCats.put(JSONObject().apply {
                        put("id", catId)
                        put("name", dispCatName)
                        put("color", colorInt)
                        put("pct", ((catPct * 10.0).roundToInt() / 10.0))
                        put("activeCount", catActiveCount)
                        put("doneCount", catDoneCount)
                        put("goals", outGoals)
                    })
                }
            }

            val annualPct = if (activeCatPcts.isNotEmpty()) {
                activeCatPcts.sum() / activeCatPcts.size
            } else {
                0.0
            }

            out.put("year", chosenYearObj?.optString("year", activeYear) ?: activeYear)
            out.put("isEn", isEn)
            out.put("hideNumbers", hideNumbers)
            out.put("annualPct", ((annualPct * 10.0).roundToInt() / 10.0))
            out.put("totalGoals", totalGoals)
            out.put("completedGoals", completedGoals)
            out.put("closestTitle", bestClosestTitle)
            out.put("closestPct", if (bestClosestPct >= 0) bestClosestPct.roundToInt() else 0)
            out.put("categories", outCats)
            return out.toString()
        } catch (_: Throwable) {
            out.put("year", defaultYear)
            out.put("isEn", fallbackIsEn)
            out.put("hideNumbers", false)
            out.put("annualPct", 0.0)
            out.put("totalGoals", 0)
            out.put("completedGoals", 0)
            out.put("closestTitle", "")
            out.put("closestPct", 0)
            out.put("categories", JSONArray())
            return out.toString()
        }
    }
}
