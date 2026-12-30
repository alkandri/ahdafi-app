package com.ahdafi.tracker.ahdafi_app

import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.WearableListenerService

class WearDataListenerService : WearableListenerService() {

    override fun onDataChanged(dataEvents: DataEventBuffer) {
        super.onDataChanged(dataEvents)
        for (event in dataEvents) {
            if (event.type == DataEvent.TYPE_CHANGED &&
                event.dataItem.uri.path == WearStore.PATH_SNAPSHOT_DATA
            ) {
                val map = DataMapItem.fromDataItem(event.dataItem).dataMap
                val payload = map.getString("payload")
                if (!payload.isNullOrBlank()) {
                    WearStore.saveSnapshotJson(applicationContext, payload)
                }
            }
        }
    }

    override fun onMessageReceived(messageEvent: MessageEvent) {
        super.onMessageReceived(messageEvent)
        if (messageEvent.path == WearStore.PATH_PUSH_SNAPSHOT_MSG) {
            val payload = String(messageEvent.data, Charsets.UTF_8)
            if (payload.isNotBlank()) {
                WearStore.saveSnapshotJson(applicationContext, payload)
            }
        }
    }
}
