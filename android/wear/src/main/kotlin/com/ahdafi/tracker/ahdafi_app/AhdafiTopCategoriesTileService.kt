package com.ahdafi.tracker.ahdafi_app

import androidx.wear.protolayout.ActionBuilders
import androidx.wear.protolayout.DimensionBuilders
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.ModifiersBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture

class AhdafiTopCategoriesTileService : TileService() {

    companion object {
        private const val IMG_ID_GRID = "top_categories_dial"
    }

    private fun buildOpenCategoryClickable(clickId: String, categoryId: String?): ModifiersBuilders.Clickable {
        val activityBuilder = ActionBuilders.AndroidActivity.Builder()
            .setPackageName(packageName)
            .setClassName(WearMainActivity::class.java.name)
        if (!categoryId.isNullOrBlank()) {
            activityBuilder.addKeyToExtraMapping(
                WearMainActivity.EXTRA_CATEGORY_ID,
                ActionBuilders.stringExtra(categoryId)
            )
        }
        return ModifiersBuilders.Clickable.Builder()
            .setId(clickId)
            .setOnClick(
                ActionBuilders.LaunchAction.Builder()
                    .setAndroidActivity(activityBuilder.build())
                    .build()
            )
            .build()
    }

    private fun quadrantTapBox(clickId: String, categoryId: String?): LayoutElementBuilders.LayoutElement {
        return LayoutElementBuilders.Box.Builder()
            .setWidth(DimensionBuilders.expand())
            .setHeight(DimensionBuilders.expand())
            .setModifiers(
                ModifiersBuilders.Modifiers.Builder()
                    .setClickable(buildOpenCategoryClickable(clickId, categoryId))
                    .build()
            )
            .build()
    }

    override fun onTileRequest(
        requestParams: RequestBuilders.TileRequest
    ): ListenableFuture<TileBuilders.Tile> {
        val snap = WearStore.loadSnapshot(applicationContext)
        if (!snap.hasSyncedOnce) {
            WearStore.requestSyncFromPhone(applicationContext)
        }
        val top4 = snap.categories.sortedByDescending { it.pct }.take(4)
        val catSig = top4.joinToString("_") { "${it.id}:${it.pct}" }
        val resVersion = "grid_${snap.year}_${snap.annualPct}_$catSig"

        val overlayQuadrants = LayoutElementBuilders.Column.Builder()
            .setWidth(DimensionBuilders.expand())
            .setHeight(DimensionBuilders.expand())
            .addContent(
                LayoutElementBuilders.Row.Builder()
                    .setWidth(DimensionBuilders.expand())
                    .setHeight(DimensionBuilders.expand())
                    .addContent(quadrantTapBox("q0", top4.getOrNull(0)?.id))
                    .addContent(quadrantTapBox("q1", top4.getOrNull(1)?.id))
                    .build()
            )
            .addContent(
                LayoutElementBuilders.Row.Builder()
                    .setWidth(DimensionBuilders.expand())
                    .setHeight(DimensionBuilders.expand())
                    .addContent(quadrantTapBox("q2", top4.getOrNull(2)?.id))
                    .addContent(quadrantTapBox("q3", top4.getOrNull(3)?.id))
                    .build()
            )
            .build()

        val root = LayoutElementBuilders.Box.Builder()
            .setWidth(DimensionBuilders.expand())
            .setHeight(DimensionBuilders.expand())
            .addContent(
                LayoutElementBuilders.Image.Builder()
                    .setResourceId(IMG_ID_GRID)
                    .setWidth(DimensionBuilders.expand())
                    .setHeight(DimensionBuilders.expand())
                    .setContentScaleMode(LayoutElementBuilders.CONTENT_SCALE_MODE_FIT)
                    .build()
            )
            .addContent(overlayQuadrants)
            .build()

        val timeline = TimelineBuilders.Timeline.Builder()
            .addTimelineEntry(
                TimelineBuilders.TimelineEntry.Builder()
                    .setLayout(
                        LayoutElementBuilders.Layout.Builder()
                            .setRoot(root)
                            .build()
                    )
                    .build()
            )
            .build()

        val tile = TileBuilders.Tile.Builder()
            .setResourcesVersion(resVersion)
            .setFreshnessIntervalMillis(15 * 60 * 1000L)
            .setTileTimeline(timeline)
            .build()

        return Futures.immediateFuture(tile)
    }

    override fun onTileResourcesRequest(
        requestParams: RequestBuilders.ResourcesRequest
    ): ListenableFuture<ResourceBuilders.Resources> {
        val snap = WearStore.loadSnapshot(applicationContext)
        val px = WatchTileRenderer.TILE_IMG_PX
        val rgbBytes = WatchTileRenderer.renderTopCategoriesTileRgb565(snap, px)

        val imgRes = ResourceBuilders.ImageResource.Builder()
            .setInlineResource(
                ResourceBuilders.InlineImageResource.Builder()
                    .setData(rgbBytes)
                    .setWidthPx(px)
                    .setHeightPx(px)
                    .setFormat(ResourceBuilders.IMAGE_FORMAT_RGB_565)
                    .build()
            )
            .build()

        val resources = ResourceBuilders.Resources.Builder()
            .setVersion(requestParams.version)
            .addIdToImageMapping(IMG_ID_GRID, imgRes)
            .build()

        return Futures.immediateFuture(resources)
    }
}
