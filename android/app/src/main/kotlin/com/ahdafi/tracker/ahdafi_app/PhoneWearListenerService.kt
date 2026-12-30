package com.ahdafi.tracker.ahdafi_app

import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.WearableListenerService

class PhoneWearListenerService : WearableListenerService() {
    override fun onMessageReceived(messageEvent: MessageEvent) {
        super.onMessageReceived(messageEvent)
        when (messageEvent.path) {
            WearSyncManager.PATH_REQUEST_SYNC_MSG -> {
                WearSyncManager.pushSnapshotToWatch(applicationContext)
            }
            WearSyncManager.PATH_STEP_GOAL_MSG -> {
                val json = String(messageEvent.data, Charsets.UTF_8)
                WearSyncManager.applyWatchGoalStep(applicationContext, json)
            }
        }
    }
}
