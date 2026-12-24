package com.ahdafi.tracker.ahdafi_app

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val widgetChannelName = "com.ahdafi.tracker/home_widget"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            widgetChannelName
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "updateWidget" -> {
                    AhdafiHomeWidgetProvider.updateAllWidgets(applicationContext)
                    result.success(true)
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
                        val email = call.argument<String>("email") ?: "alkandri13@gmail.com"
                        val subject = call.argument<String>("subject") ?: "تطبيق أهدافي السنوية"
                        val intent = Intent(Intent.ACTION_SENDTO).apply {
                            data = Uri.parse("mailto:$email?subject=${Uri.encode(subject)}")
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
}
