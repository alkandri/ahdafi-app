package com.ahdafi.tracker.ahdafi_app

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.view.WindowManager
import com.google.android.gms.wearable.Wearable
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val widgetChannelName = "com.ahdafi.tracker/home_widget"
    private val emailRegex = Regex("^[A-Za-z0-9+_.-]+@[A-Za-z0-9.-]+$")
    private var methodChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            widgetChannelName
        )
        methodChannel = channel

        WearSyncManager.onWatchUpdatedPhoneDb = {
            runOnUiThread {
                try {
                    methodChannel?.invokeMethod("onWatchDataUpdated", null)
                } catch (_: Throwable) {
                }
            }
        }

        // Push fresh snapshot on phone app launch
        WearSyncManager.pushSnapshotToWatch(applicationContext)

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "updateWidget" -> {
                    AhdafiHomeWidgetProvider.updateAllWidgets(applicationContext)
                    result.success(true)
                }
                "syncWatch" -> {
                    try {
                        WearSyncManager.pushSnapshotToWatch(applicationContext)
                        Wearable.getNodeClient(applicationContext).connectedNodes
                            .addOnSuccessListener { nodes ->
                                val names = nodes.joinToString(", ") { it.displayName }
                                result.success(
                                    mapOf(
                                        "connectedCount" to nodes.size,
                                        "watchNames" to names
                                    )
                                )
                            }
                            .addOnFailureListener {
                                result.success(
                                    mapOf(
                                        "connectedCount" to 0,
                                        "watchNames" to ""
                                    )
                                )
                            }
                    } catch (_: Throwable) {
                        result.success(
                            mapOf(
                                "connectedCount" to 0,
                                "watchNames" to ""
                            )
                        )
                    }
                }
                "setSecureScreen" -> {
                    try {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        runOnUiThread {
                            if (enabled) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            }
                        }
                        result.success(true)
                    } catch (_: Throwable) {
                        result.success(false)
                    }
                }
                "requestPinWidget" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val size = call.argument<String>("size")
                            val providerClass =
                                AhdafiHomeWidgetProvider.providerClassForSize(size)
                            val appWidgetManager =
                                AppWidgetManager.getInstance(applicationContext)
                            val provider = ComponentName(
                                applicationContext,
                                providerClass
                            )
                            if (appWidgetManager.isRequestPinAppWidgetSupported) {
                                val pinned = appWidgetManager.requestPinAppWidget(
                                    provider,
                                    null,
                                    null
                                )
                                result.success(pinned)
                                return@setMethodCallHandler
                            }
                        }
                        result.success(false)
                    } catch (_: Throwable) {
                        result.success(false)
                    }
                }
                "openEmail" -> {
                    try {
                        val rawEmail = call.argument<String>("email")?.trim() ?: "alkandri13@gmail.com"
                        val safeEmail = if (emailRegex.matches(rawEmail)) rawEmail else "alkandri13@gmail.com"
                        val subject = (call.argument<String>("subject") ?: "تطبيق أهدافي السنوية").take(120)
                        val mailUri = Uri.fromParts("mailto", safeEmail, null)
                        val intent = Intent(Intent.ACTION_SENDTO, mailUri).apply {
                            putExtra(Intent.EXTRA_SUBJECT, subject)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (_: Throwable) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        if (WearSyncManager.onWatchUpdatedPhoneDb != null) {
            WearSyncManager.onWatchUpdatedPhoneDb = null
        }
        methodChannel = null
        super.onDestroy()
    }
}
