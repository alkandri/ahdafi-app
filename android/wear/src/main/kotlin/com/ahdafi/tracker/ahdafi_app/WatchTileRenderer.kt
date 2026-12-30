package com.ahdafi.tracker.ahdafi_app

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import java.io.ByteArrayOutputStream
import java.util.Locale
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt

object WatchTileRenderer {

    fun formatCleanPct(pct: Double, forceInt: Boolean = false): String {
        val rounded1 = (pct * 10.0).roundToInt() / 10.0
        if (forceInt || abs(rounded1) >= 100.0 || abs(rounded1 - rounded1.roundToInt()) < 0.05) {
            return "${rounded1.roundToInt()}%"
        }
        return String.format(Locale.US, "%.1f%%", rounded1)
    }

    fun renderHeaderRingBitmap(snapshot: WatchSnapshot, sizePx: Int = 220): Bitmap {
        val bmp = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        val strokeW = sizePx * 0.115f
        val pad = strokeW / 2f + 6f
        val oval = RectF(pad, pad, sizePx - pad, sizePx - pad)

        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = strokeW
            color = Color.parseColor("#24FFFFFF")
        }
        canvas.drawArc(oval, 0f, 360f, false, trackPaint)

        drawCategoryArcs(canvas, oval, strokeW, snapshot.categories)

        val yrPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#38BDF8")
            textAlign = Paint.Align.CENTER
            textSize = sizePx * 0.10f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        canvas.drawText(snapshot.year, sizePx / 2f, sizePx / 2f - sizePx * 0.09f, yrPaint)

        val pctPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textAlign = Paint.Align.CENTER
            textSize = sizePx * 0.19f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        canvas.drawText(
            formatCleanPct(snapshot.annualPct),
            sizePx / 2f,
            sizePx / 2f + sizePx * 0.12f,
            pctPaint
        )
        return bmp
    }

    const val TILE_IMG_PX = 280

    fun renderAnnualRingTileRgb565(snapshot: WatchSnapshot, sizePx: Int = TILE_IMG_PX): ByteArray {
        val scale = sizePx / 384f
        val bmp = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        canvas.scale(scale, scale)
        drawDialBackground(canvas, 384)

        val strokeW = 24f
        val pad = 26f
        val oval = RectF(pad, pad, 384f - pad, 384f - pad)

        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = strokeW
            color = Color.parseColor("#22FFFFFF")
        }
        canvas.drawArc(oval, 0f, 360f, false, trackPaint)
        drawCategoryArcs(canvas, oval, strokeW, snapshot.categories)

        val cx = 192f
        val titleStr = if (snapshot.isEn) "Ahdafi ${snapshot.year}" else "أهدافي ${snapshot.year}"
        val titlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#38BDF8")
            textAlign = Paint.Align.CENTER
            textSize = 21f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        canvas.drawText(titleStr, cx, 122f, titlePaint)

        val pctPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textAlign = Paint.Align.CENTER
            textSize = 54f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        canvas.drawText(formatCleanPct(snapshot.annualPct), cx, 184f, pctPaint)

        val subStr = when {
            !snapshot.hasSyncedOnce ->
                if (snapshot.isEn) "Tap to sync with phone" else "اضغط للمزامنة مع الموبايل"
            snapshot.totalGoals == 0 ->
                if (snapshot.isEn) "Add goals on your phone" else "أضف أهدافك من الموبايل"
            snapshot.isEn ->
                "${snapshot.completedGoals} of ${snapshot.totalGoals} done"
            else ->
                "${snapshot.completedGoals} من ${snapshot.totalGoals} مكتمل"
        }
        val subPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#CBD5E1")
            textAlign = Paint.Align.CENTER
            textSize = 19f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        canvas.drawText(subStr, cx, 218f, subPaint)

        if (snapshot.closestTitle.isNotBlank()) {
            val shortTitle = if (snapshot.closestTitle.length > 16) {
                snapshot.closestTitle.take(15) + "…"
            } else {
                snapshot.closestTitle
            }
            val badgeText = "🔥 $shortTitle (${snapshot.closestPct}%)"
            val badgePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.parseColor("#7DD3FC")
                textAlign = Paint.Align.CENTER
                textSize = 16.5f
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            }
            canvas.drawText(badgeText, cx, 250f, badgePaint)
        }

        val btnRect = RectF(cx - 72f, 272f, cx + 72f, 308f)
        val btnPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#38BDF8")
            style = Paint.Style.FILL
        }
        canvas.drawRoundRect(btnRect, 99f, 99f, btnPaint)

        val btnTxtPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#020617")
            textAlign = Paint.Align.CENTER
            textSize = 17.5f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        val cta = if (snapshot.isEn) "Open Goals →" else "فتح الأهداف ←"
        canvas.drawText(cta, cx, 296f, btnTxtPaint)

        return bitmapToRgb565Bytes(bmp)
    }

    fun renderTopCategoriesTileRgb565(snapshot: WatchSnapshot, sizePx: Int = TILE_IMG_PX): ByteArray {
        val scale = sizePx / 384f
        val bmp = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        canvas.scale(scale, scale)
        drawDialBackground(canvas, 384)

        val cx = 192f
        val hdr = if (snapshot.isEn) {
            "Top Categories • ${formatCleanPct(snapshot.annualPct, forceInt = true)}"
        } else {
            "أهم مجالاتي • ${formatCleanPct(snapshot.annualPct, forceInt = true)}"
        }
        val hdrPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#38BDF8")
            textAlign = Paint.Align.CENTER
            textSize = 19.5f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        canvas.drawText(hdr, cx, 56f, hdrPaint)

        val top4 = snapshot.categories.sortedByDescending { it.pct }.take(4)
        if (top4.isEmpty()) {
            val emptyPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.parseColor("#CBD5E1")
                textAlign = Paint.Align.CENTER
                textSize = 20f
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            }
            val msg = if (snapshot.isEn) "Tap to sync categories" else "اضغط لمزامنة مجالاتك"
            canvas.drawText(msg, cx, cx, emptyPaint)
            return bitmapToRgb565Bytes(bmp)
        }

        val cardBgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#16FFFFFF")
            style = Paint.Style.FILL
        }
        val ringTrackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#26FFFFFF")
            style = Paint.Style.STROKE
            strokeWidth = 8.5f
        }
        val ringFillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 8.5f
            strokeCap = Paint.Cap.ROUND
        }
        val pctTxtPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textAlign = Paint.Align.CENTER
            textSize = 18.5f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        val nameTxtPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#E2E8F0")
            textAlign = Paint.Align.CENTER
            textSize = 16.5f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }

        val cardW = 126f
        val cardH = 114f
        val gap = 12f
        val startX = cx - cardW - gap / 2f
        val startY = 74f

        for (idx in top4.indices) {
            val cat = top4[idx]
            val col = idx % 2
            val row = idx / 2
            val left = startX + col * (cardW + gap)
            val top = startY + row * (cardH + gap)
            val rect = RectF(left, top, left + cardW, top + cardH)
            canvas.drawRoundRect(rect, 24f, 24f, cardBgPaint)

            val ringR = 31f
            val rcx = left + cardW / 2f
            val rcy = top + 44f
            val ringRect = RectF(rcx - ringR, rcy - ringR, rcx + ringR, rcy + ringR)
            canvas.drawArc(ringRect, 0f, 360f, false, ringTrackPaint)

            val sweep = ((cat.pct.coerceIn(0.0, 100.0) / 100.0) * 360.0).toFloat()
            if (sweep > 0.5f) {
                ringFillPaint.color = cat.color
                canvas.drawArc(ringRect, -90f, sweep, false, ringFillPaint)
            }

            canvas.drawText(formatCleanPct(cat.pct, forceInt = true), rcx, rcy + 6.5f, pctTxtPaint)
            val shortName = if (cat.name.length > 11) cat.name.take(10) + "…" else cat.name
            canvas.drawText(shortName, rcx, top + cardH - 12f, nameTxtPaint)
        }

        val footPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#94A3B8")
            textAlign = Paint.Align.CENTER
            textSize = 15.5f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        val foot = if (snapshot.isEn) "Tap any category" else "اضغط أي مجال للتحديث"
        canvas.drawText(foot, cx, 342f, footPaint)

        return bitmapToRgb565Bytes(bmp)
    }

    private fun drawDialBackground(canvas: Canvas, sizePx: Int) {
        val c = sizePx / 2f
        val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = RadialGradient(
                c,
                sizePx * 0.30f,
                c,
                intArrayOf(
                    Color.parseColor("#0F1D32"),
                    Color.parseColor("#040812")
                ),
                floatArrayOf(0f, 1f),
                Shader.TileMode.CLAMP
            )
        }
        canvas.drawCircle(c, c, c, bgPaint)
    }

    private fun drawCategoryArcs(
        canvas: Canvas,
        oval: RectF,
        strokeW: Float,
        categories: List<WatchCategory>
    ) {
        if (categories.isEmpty()) return
        val slicePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = strokeW
            strokeCap = Paint.Cap.ROUND
        }
        val count = categories.size
        val fullSlot = 360f / count
        val gap = if (count > 1) 7f else 0f
        val usableSlot = max(6f, fullSlot - gap)

        for (i in categories.indices) {
            val cat = categories[i]
            val startDeg = -90f + i * fullSlot + gap / 2f
            slicePaint.color = Color.argb(
                45,
                Color.red(cat.color),
                Color.green(cat.color),
                Color.blue(cat.color)
            )
            canvas.drawArc(oval, startDeg, usableSlot, false, slicePaint)

            val ratio = (cat.pct.coerceIn(0.0, 100.0) / 100.0).toFloat()
            if (ratio > 0.01f) {
                slicePaint.color = cat.color
                canvas.drawArc(oval, startDeg, max(3f, usableSlot * ratio), false, slicePaint)
            }
        }
    }

    private fun bitmapToRgb565Bytes(argbBmp: Bitmap): ByteArray {
        val rgb565 = argbBmp.copy(Bitmap.Config.RGB_565, false)
        val buf = java.nio.ByteBuffer.allocate(rgb565.byteCount)
        rgb565.copyPixelsToBuffer(buf)
        return buf.array()
    }
}
