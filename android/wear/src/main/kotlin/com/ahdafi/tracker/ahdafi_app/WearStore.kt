package com.ahdafi.tracker.ahdafi_app

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.Wearable
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.Locale
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

data class WatchGoal(
    val id: String,
    val title: String,
    val pct: Double,
    val rawPct: Double,
    val displayValue: String,
    val primaryDelta: Double,
    val primaryLabel: String,
    val secondaryDelta: Double,
    val secondaryLabel: String
)

data class WatchCategory(
    val id: String,
    val name: String,
    val color: Int,
    val pct: Double,
    val activeCount: Int,
    val doneCount: Int,
    val goals: List<WatchGoal>
)

data class WatchSnapshot(
    val year: String,
    val isEn: Boolean,
    val hideNumbers: Boolean,
    val annualPct: Double,
    val totalGoals: Int,
    val completedGoals: Int,
    val closestTitle: String,
    val closestPct: Int,
    val categories: List<WatchCategory>,
    val hasSyncedOnce: Boolean
)

object WearStore {
    const val PATH_SNAPSHOT_DATA = "/ahdafi/watch_snapshot_v1"
    const val PATH_PUSH_SNAPSHOT_MSG = "/ahdafi/push_snapshot"
    const val PATH_REQUEST_SYNC_MSG = "/ahdafi/request_sync"
    const val PATH_STEP_GOAL_MSG = "/ahdafi/step_goal"

    private const val PREFS_NAME = "ahdafi_wear_store_v1"
    private const val KEY_JSON = "snapshot_json"

    @Volatile
    var onLiveSnapshotChanged: (() -> Unit)? = null

    fun saveSnapshotJson(context: Context, jsonStr: String) {
        if (jsonStr.isBlank()) return
        val appCtx = context.applicationContext
        appCtx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_JSON, jsonStr)
            .apply()
        refreshAllWatchSurfaces(appCtx)
        onLiveSnapshotChanged?.invoke()
    }

    fun loadSnapshot(context: Context): WatchSnapshot {
        val defaultYear = Calendar.getInstance().get(Calendar.YEAR).toString()
        val fallbackIsEn = Locale.getDefault().language == "en"
        val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_JSON, null)
        if (raw.isNullOrBlank()) {
            return WatchSnapshot(
                year = defaultYear,
                isEn = fallbackIsEn,
                hideNumbers = false,
                annualPct = 0.0,
                totalGoals = 0,
                completedGoals = 0,
                closestTitle = "",
                closestPct = 0,
                categories = emptyList(),
                hasSyncedOnce = false
            )
        }
        return try {
            val root = JSONObject(raw)
            val catsJson = root.optJSONArray("categories") ?: JSONArray()
            val cats = mutableListOf<WatchCategory>()
            for (i in 0 until catsJson.length()) {
                val c = catsJson.optJSONObject(i) ?: continue
                val gArr = c.optJSONArray("goals") ?: JSONArray()
                val goals = mutableListOf<WatchGoal>()
                for (j in 0 until gArr.length()) {
                    val g = gArr.optJSONObject(j) ?: continue
                    goals.add(
                        WatchGoal(
                            id = g.optString("id", ""),
                            title = g.optString("title", ""),
                            pct = g.optDouble("pct", 0.0),
                            rawPct = g.optDouble("rawPct", 0.0),
                            displayValue = g.optString("displayValue", ""),
                            primaryDelta = g.optDouble("primaryDelta", 1.0),
                            primaryLabel = g.optString("primaryLabel", "+1"),
                            secondaryDelta = g.optDouble("secondaryDelta", -1.0),
                            secondaryLabel = g.optString("secondaryLabel", "-1")
                        )
                    )
                }
                cats.add(
                    WatchCategory(
                        id = c.optString("id", ""),
                        name = c.optString("name", ""),
                        color = c.optInt("color", 0xFF38BDF8.toInt()),
                        pct = c.optDouble("pct", 0.0),
                        activeCount = c.optInt("activeCount", goals.size),
                        doneCount = c.optInt("doneCount", 0),
                        goals = goals
                    )
                )
            }
            WatchSnapshot(
                year = root.optString("year", defaultYear),
                isEn = root.optBoolean("isEn", fallbackIsEn),
                hideNumbers = root.optBoolean("hideNumbers", false),
                annualPct = root.optDouble("annualPct", 0.0),
                totalGoals = root.optInt("totalGoals", 0),
                completedGoals = root.optInt("completedGoals", 0),
                closestTitle = root.optString("closestTitle", ""),
                closestPct = root.optInt("closestPct", 0),
                categories = cats,
                hasSyncedOnce = true
            )
        } catch (_: Throwable) {
            WatchSnapshot(
                year = defaultYear,
                isEn = fallbackIsEn,
                hideNumbers = false,
                annualPct = 0.0,
                totalGoals = 0,
                completedGoals = 0,
                closestTitle = "",
                closestPct = 0,
                categories = emptyList(),
                hasSyncedOnce = false
            )
        }
    }

    fun requestSyncFromPhone(context: Context, onComplete: ((Boolean) -> Unit)? = null) {
        val appCtx = context.applicationContext
        try {
            // 1. Pull latest DataItem from Wearable DataClient cache immediately
            Wearable.getDataClient(appCtx).dataItems
                .addOnSuccessListener { buffer ->
                    var found = false
                    try {
                        for (item in buffer) {
                            if (item.uri.path == PATH_SNAPSHOT_DATA) {
                                val map = DataMapItem.fromDataItem(item).dataMap
                                val payload = map.getString("payload")
                                if (!payload.isNullOrBlank()) {
                                    saveSnapshotJson(appCtx, payload)
                                    found = true
                                }
                            }
                        }
                    } finally {
                        buffer.release()
                    }
                    if (found) {
                        onComplete?.invoke(true)
                    }
                }

            // 2. Ask paired phone to push fresh snapshot via MessageClient
            Wearable.getNodeClient(appCtx).connectedNodes
                .addOnSuccessListener { nodes ->
                    if (nodes.isEmpty()) {
                        onComplete?.invoke(false)
                        return@addOnSuccessListener
                    }
                    for (node in nodes) {
                        Wearable.getMessageClient(appCtx)
                            .sendMessage(node.id, PATH_REQUEST_SYNC_MSG, ByteArray(0))
                    }
                    onComplete?.invoke(true)
                }
                .addOnFailureListener {
                    onComplete?.invoke(false)
                }
        } catch (_: Throwable) {
            onComplete?.invoke(false)
        }
    }

    fun stepGoalFromWatch(
        context: Context,
        year: String,
        categoryId: String,
        goalId: String,
        delta: Double
    ) {
        val appCtx = context.applicationContext
        // 1. Optimistic local percentage bump for instant 0ms wrist feedback
        try {
            val prefs = appCtx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_JSON, null)
            if (!raw.isNullOrBlank()) {
                val root = JSONObject(raw)
                val catsArr = root.optJSONArray("categories")
                if (catsArr != null) {
                    val activeCatPcts = mutableListOf<Double>()
                    var doneTotal = 0
                    for (i in 0 until catsArr.length()) {
                        val c = catsArr.optJSONObject(i) ?: continue
                        val gArr = c.optJSONArray("goals") ?: JSONArray()
                        var sumPct = 0.0
                        var catDone = 0
                        for (j in 0 until gArr.length()) {
                            val g = gArr.optJSONObject(j) ?: continue
                            var p = g.optDouble("pct", 0.0)
                            if (c.optString("id") == categoryId && g.optString("id") == goalId) {
                                val sign = if (delta * g.optDouble("primaryDelta", 1.0) >= 0) 1.0 else -1.0
                                p = min(100.0, max(0.0, p + sign * 4.0))
                                g.put("pct", (p * 10.0).roundToInt() / 10.0)
                            }
                            if (p >= 100.0) {
                                catDone++
                                doneTotal++
                            }
                            sumPct += p
                        }
                        if (gArr.length() > 0) {
                            val cp = sumPct / gArr.length()
                            c.put("pct", (cp * 10.0).roundToInt() / 10.0)
                            c.put("doneCount", catDone)
                            activeCatPcts.add(cp)
                        }
                    }
                    if (activeCatPcts.isNotEmpty()) {
                        val annual = activeCatPcts.sum() / activeCatPcts.size
                        root.put("annualPct", (annual * 10.0).roundToInt() / 10.0)
                    }
                    root.put("completedGoals", doneTotal)
                    saveSnapshotJson(appCtx, root.toString())
                }
            }
        } catch (_: Throwable) {
        }

        // 2. Send authoritative step command to paired phone
        try {
            val msgJson = JSONObject().apply {
                put("year", year)
                put("categoryId", categoryId)
                put("goalId", goalId)
                put("delta", delta)
            }.toString().toByteArray(Charsets.UTF_8)

            Wearable.getNodeClient(appCtx).connectedNodes.addOnSuccessListener { nodes ->
                for (node in nodes) {
                    Wearable.getMessageClient(appCtx)
                        .sendMessage(node.id, PATH_STEP_GOAL_MSG, msgJson)
                }
            }
        } catch (_: Throwable) {
        }
    }

    fun refreshAllWatchSurfaces(context: Context) {
        val appCtx = context.applicationContext
        try {
            val updater = TileService.getUpdater(appCtx)
            updater.requestUpdate(AhdafiAnnualRingTileService::class.java)
            updater.requestUpdate(AhdafiTopCategoriesTileService::class.java)
        } catch (_: Throwable) {
        }
        try {
            ComplicationDataSourceUpdateRequester.create(
                appCtx,
                ComponentName(appCtx, AhdafiComplicationService::class.java)
            ).requestUpdateAll()
        } catch (_: Throwable) {
        }
    }
}
