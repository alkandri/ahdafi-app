package com.ahdafi.tracker.ahdafi_app

import android.app.PendingIntent
import android.content.Intent
import android.graphics.drawable.Icon
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.MonochromaticImage
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.RangedValueComplicationData
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceService
import androidx.wear.watchface.complications.datasource.ComplicationRequest

class AhdafiComplicationService : ComplicationDataSourceService() {

    override fun getPreviewData(type: ComplicationType): ComplicationData? {
        return buildComplicationData(
            type = type,
            pct = 75.0,
            completed = 12,
            total = 16,
            isEn = false,
            tapAction = null
        )
    }

    override fun onComplicationRequest(
        request: ComplicationRequest,
        listener: ComplicationRequestListener
    ) {
        val snap = WearStore.loadSnapshot(applicationContext)
        val launchIntent = Intent(applicationContext, WearMainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val tapPending = PendingIntent.getActivity(
            applicationContext,
            701,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val data = buildComplicationData(
            type = request.complicationType,
            pct = snap.annualPct,
            completed = snap.completedGoals,
            total = snap.totalGoals,
            isEn = snap.isEn,
            tapAction = tapPending
        )
        listener.onComplicationData(data)
    }

    private fun buildComplicationData(
        type: ComplicationType,
        pct: Double,
        completed: Int,
        total: Int,
        isEn: Boolean,
        tapAction: PendingIntent?
    ): ComplicationData? {
        val clamped = pct.toFloat().coerceIn(0f, 100f)
        val pctStr = WatchTileRenderer.formatCleanPct(pct, forceInt = true)
        val shortTitle = if (isEn) "Goals" else "أهدافي"
        val descStr = if (isEn) {
            "Annual Goals: $pctStr ($completed/$total)"
        } else {
            "أهدافي السنوية: $pctStr ($completed/$total)"
        }

        val monoImg = MonochromaticImage.Builder(
            Icon.createWithResource(applicationContext, R.drawable.ic_complication_target)
        ).build()

        val descText = PlainComplicationText.Builder(descStr).build()
        val shortText = PlainComplicationText.Builder(pctStr).build()
        val titleText = PlainComplicationText.Builder(shortTitle).build()

        return when (type) {
            ComplicationType.RANGED_VALUE -> RangedValueComplicationData.Builder(
                value = clamped,
                min = 0f,
                max = 100f,
                contentDescription = descText
            )
                .setText(shortText)
                .setTitle(titleText)
                .setMonochromaticImage(monoImg)
                .setTapAction(tapAction)
                .build()

            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(
                text = shortText,
                contentDescription = descText
            )
                .setTitle(titleText)
                .setMonochromaticImage(monoImg)
                .setTapAction(tapAction)
                .build()

            ComplicationType.LONG_TEXT -> {
                val longLabel = if (total > 0) {
                    if (isEn) "Goals $pctStr ($completed/$total)" else "أهدافي $pctStr ($completed/$total)"
                } else {
                    if (isEn) "Annual Goals $pctStr" else "أهدافي السنوية $pctStr"
                }
                LongTextComplicationData.Builder(
                    text = PlainComplicationText.Builder(longLabel).build(),
                    contentDescription = descText
                )
                    .setMonochromaticImage(monoImg)
                    .setTapAction(tapAction)
                    .build()
            }

            else -> null
        }
    }
}
