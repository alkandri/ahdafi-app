package com.ahdafi.tracker.ahdafi_app

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import kotlin.math.roundToInt

class WearMainActivity : Activity() {

    companion object {
        const val EXTRA_CATEGORY_ID = "extra_category_id"
    }

    private var selectedCategoryId: String? = null
    private lateinit var scrollView: ScrollView
    private lateinit var contentColumn: LinearLayout

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        selectedCategoryId = intent?.getStringExtra(EXTRA_CATEGORY_ID)?.takeIf { it.isNotBlank() }

        scrollView = ScrollView(this).apply {
            setBackgroundColor(Color.parseColor("#05080F"))
            isVerticalScrollBarEnabled = true
            isFocusable = true
            isFocusableInTouchMode = true
        }

        contentColumn = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(18), dp(28), dp(18), dp(42))
        }

        scrollView.addView(
            contentColumn,
            ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            )
        )
        setContentView(scrollView)

        // Focus ScrollView so Google Pixel Watch rotary crown & Samsung rotating bezel scroll smoothly
        scrollView.requestFocus()

        WearStore.onLiveSnapshotChanged = {
            runOnUiThread {
                if (!isFinishing && !isDestroyed) {
                    renderUi()
                }
            }
        }

        renderUi()
        WearStore.requestSyncFromPhone(this)
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        setIntent(intent)
        val extraCat = intent?.getStringExtra(EXTRA_CATEGORY_ID)?.takeIf { it.isNotBlank() }
        if (extraCat != null) {
            selectedCategoryId = extraCat
            renderUi()
            scrollView.scrollTo(0, 0)
        }
    }

    override fun onResume() {
        super.onResume()
        scrollView.requestFocus()
        WearStore.requestSyncFromPhone(this)
        renderUi()
    }

    override fun onDestroy() {
        WearStore.onLiveSnapshotChanged = null
        super.onDestroy()
    }

    override fun onBackPressed() {
        if (selectedCategoryId != null) {
            selectedCategoryId = null
            renderUi()
            scrollView.scrollTo(0, 0)
            scrollView.requestFocus()
            return
        }
        super.onBackPressed()
    }

    private fun renderUi() {
        val snap = WearStore.loadSnapshot(this)
        window.decorView.layoutDirection =
            if (snap.isEn) View.LAYOUT_DIRECTION_LTR else View.LAYOUT_DIRECTION_RTL

        contentColumn.removeAllViews()

        val activeCat = selectedCategoryId?.let { id ->
            snap.categories.firstOrNull { it.id == id }
        }

        if (activeCat != null) {
            renderCategoryDetail(snap, activeCat)
        } else {
            selectedCategoryId = null
            renderHomeOverview(snap)
        }
    }

    private fun renderHomeOverview(snap: WatchSnapshot) {
        // 1. Mini Segmented Annual Ring
        val ringImg = ImageView(this).apply {
            setImageBitmap(WatchTileRenderer.renderHeaderRingBitmap(snap, dp(126)))
        }
        contentColumn.addView(
            ringImg,
            LinearLayout.LayoutParams(dp(126), dp(126)).apply {
                bottomMargin = dp(6)
            }
        )

        // 2. Completed Count Headline
        val statusText = when {
            !snap.hasSyncedOnce ->
                if (snap.isEn) "Connecting to your phone…" else "اضغط مزامنة لجلب أهدافك من الموبايل"
            snap.totalGoals == 0 ->
                if (snap.isEn) "No active goals for ${snap.year}" else "لا توجد أهداف نشطة لسنة ${snap.year}"
            snap.isEn ->
                "${snap.completedGoals} of ${snap.totalGoals} goals done"
            else ->
                "${snap.completedGoals} من ${snap.totalGoals} هدف مكتمل"
        }

        contentColumn.addView(
            TextView(this).apply {
                text = statusText
                gravity = Gravity.CENTER
                setTextColor(Color.parseColor("#E2E8F0"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            },
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = dp(10)
            }
        )

        // 3. Categories List
        for (cat in snap.categories) {
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                background = roundedBg(Color.parseColor("#141F33"), dp(18), Color.parseColor("#24344F"))
                setPadding(dp(13), dp(10), dp(13), dp(10))
                isClickable = true
                isFocusable = true
                setOnClickListener { view ->
                    view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                    selectedCategoryId = cat.id
                    renderUi()
                    scrollView.scrollTo(0, 0)
                    scrollView.requestFocus()
                }
            }

            val dot = View(this).apply {
                background = roundedBg(cat.color, dp(99))
            }
            row.addView(dot, LinearLayout.LayoutParams(dp(10), dp(10)))

            val nameView = TextView(this).apply {
                text = cat.name
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                setPadding(dp(8), 0, dp(8), 0)
            }
            row.addView(
                nameView,
                LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            )

            val pctView = TextView(this).apply {
                text = WatchTileRenderer.formatCleanPct(cat.pct, forceInt = true)
                textDirection = View.TEXT_DIRECTION_LTR
                setTextColor(cat.color)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            }
            row.addView(pctView)

            contentColumn.addView(
                row,
                LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                ).apply {
                    bottomMargin = dp(7)
                }
            )
        }

        // 4. Sync with Phone Pill Button
        val syncBtn = TextView(this).apply {
            text = if (snap.isEn) "🔄 Sync with Phone" else "🔄 مزامنة مع الموبايل"
            gravity = Gravity.CENTER
            setTextColor(Color.parseColor("#020617"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            background = roundedBg(Color.parseColor("#38BDF8"), dp(99))
            setPadding(dp(16), dp(9), dp(16), dp(9))
            isClickable = true
            isFocusable = true
            setOnClickListener { view ->
                view.performHapticFeedback(HapticFeedbackConstants.CONFIRM)
                WearStore.requestSyncFromPhone(this@WearMainActivity) { ok ->
                    runOnUiThread {
                        val msg = if (ok) {
                            if (snap.isEn) "Synced ✓" else "تم طلب المزامنة ✓"
                        } else {
                            if (snap.isEn) "Open Ahdafi on phone via Bluetooth" else "تأكد من اتصال البلوتوث بالموبايل"
                        }
                        Toast.makeText(this@WearMainActivity, msg, Toast.LENGTH_SHORT).show()
                        renderUi()
                    }
                }
            }
        }
        contentColumn.addView(
            syncBtn,
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                topMargin = dp(8)
            }
        )
    }

    private fun renderCategoryDetail(snap: WatchSnapshot, cat: WatchCategory) {
        // Back Pill
        val backBtn = TextView(this).apply {
            text = if (snap.isEn) "← All Categories" else "← كل المجالات"
            gravity = Gravity.CENTER
            setTextColor(Color.parseColor("#CBD5E1"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            background = roundedBg(Color.parseColor("#1E293B"), dp(99))
            setPadding(dp(14), dp(6), dp(14), dp(6))
            isClickable = true
            setOnClickListener { view ->
                view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                selectedCategoryId = null
                renderUi()
                scrollView.scrollTo(0, 0)
                scrollView.requestFocus()
            }
        }
        contentColumn.addView(
            backBtn,
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = dp(8)
            }
        )

        // Category Title + %
        val hdr = TextView(this).apply {
            text = "${cat.name} • ${WatchTileRenderer.formatCleanPct(cat.pct, forceInt = true)}"
            gravity = Gravity.CENTER
            setTextColor(cat.color)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14.5f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        contentColumn.addView(
            hdr,
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = dp(10)
            }
        )

        if (cat.goals.isEmpty()) {
            contentColumn.addView(
                TextView(this).apply {
                    text = if (snap.isEn) "No active goals in this category" else "لا توجد أهداف نشطة في هذا المجال"
                    gravity = Gravity.CENTER
                    setTextColor(Color.parseColor("#94A3B8"))
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                }
            )
            return
        }

        for (goal in cat.goals) {
            val card = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                background = roundedBg(Color.parseColor("#141F33"), dp(18), Color.parseColor("#24344F"))
                setPadding(dp(12), dp(10), dp(12), dp(10))
            }

            val titleRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
            }
            val titleTxt = TextView(this).apply {
                val prefix = if (goal.rawPct >= 100.0) "🏅 " else ""
                text = "$prefix${goal.title}"
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            }
            titleRow.addView(
                titleTxt,
                LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            )
            val pctBadge = TextView(this).apply {
                text = "${goal.pct.roundToInt()}%"
                textDirection = View.TEXT_DIRECTION_LTR
                setTextColor(cat.color)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                setPadding(dp(6), 0, 0, 0)
            }
            titleRow.addView(pctBadge)
            card.addView(titleRow)

            // Value & Step Buttons Row
            val ctrlRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(0, dp(7), 0, 0)
            }

            val valTxt = TextView(this).apply {
                text = goal.displayValue
                textDirection = View.TEXT_DIRECTION_LTR
                setTextColor(Color.parseColor("#CBD5E1"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            }
            ctrlRow.addView(
                valTxt,
                LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            )

            val secBtn = TextView(this).apply {
                text = goal.secondaryLabel
                textDirection = View.TEXT_DIRECTION_LTR
                gravity = Gravity.CENTER
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                background = roundedBg(Color.parseColor("#26354D"), dp(99))
                setPadding(dp(10), dp(5), dp(10), dp(5))
                isClickable = true
                setOnClickListener { view ->
                    view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                    WearStore.stepGoalFromWatch(
                        this@WearMainActivity,
                        snap.year,
                        cat.id,
                        goal.id,
                        goal.secondaryDelta
                    )
                }
            }
            ctrlRow.addView(
                secBtn,
                LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                ).apply {
                    marginEnd = dp(6)
                }
            )

            val priBtn = TextView(this).apply {
                text = goal.primaryLabel
                textDirection = View.TEXT_DIRECTION_LTR
                gravity = Gravity.CENTER
                setTextColor(Color.parseColor("#020617"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                background = roundedBg(cat.color, dp(99))
                setPadding(dp(11), dp(5), dp(11), dp(5))
                isClickable = true
                setOnClickListener { view ->
                    view.performHapticFeedback(HapticFeedbackConstants.CONFIRM)
                    WearStore.stepGoalFromWatch(
                        this@WearMainActivity,
                        snap.year,
                        cat.id,
                        goal.id,
                        goal.primaryDelta
                    )
                }
            }
            ctrlRow.addView(priBtn)

            card.addView(ctrlRow)

            contentColumn.addView(
                card,
                LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                ).apply {
                    bottomMargin = dp(8)
                }
            )
        }
    }

    private fun roundedBg(fillColor: Int, radiusPx: Int, strokeColor: Int? = null): GradientDrawable {
        return GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = radiusPx.toFloat()
            setColor(fillColor)
            if (strokeColor != null) {
                setStroke(dp(1), strokeColor)
            }
        }
    }

    private fun dp(value: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).roundToInt()
    }
}
