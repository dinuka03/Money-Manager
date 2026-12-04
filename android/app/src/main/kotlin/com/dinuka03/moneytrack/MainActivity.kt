package com.dinuka03.moneytrack

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var notificationRoute: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        acceptRoute(intent)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "moneytrack/reminders")
        channel?.setMethodCallHandler { call, result ->
            val reminders = Reminders(this)
            try {
                when (call.method) {
                    "state" -> result.success(reminders.state())
                    "save" -> {
                        reminders.save(call.arguments as Map<*, *>)
                        result.success(null)
                    }
                    "quick" -> {
                        reminders.quick(call.argument<Boolean>("enabled") == true, call.argument<Boolean>("hideAmounts") != false)
                        result.success(null)
                    }
                    "snooze" -> {
                        reminders.setSnooze(call.argument<Int>("minutes") ?: 10)
                        result.success(null)
                    }
                    "refreshQuick" -> {
                        reminders.refreshQuick()
                        result.success(null)
                    }
                    "takeRoute" -> result.success(notificationRoute.also { notificationRoute = null })
                    "notifications" -> {
                        if (Build.VERSION.SDK_INT >= 33 && !reminders.canNotify &&
                            !getPreferences(MODE_PRIVATE).getBoolean("askedNotifications", false)) {
                            getPreferences(MODE_PRIVATE).edit().putBoolean("askedNotifications", true).apply()
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
                        } else {
                            startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
                        }
                        result.success(null)
                    }
                    "exact" -> {
                        if (Build.VERSION.SDK_INT >= 31) startActivity(Intent(
                            Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName"),
                        ))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("reminders", "Android could not complete the reminder operation.", null)
            }
        }
    }

    override fun onResume() {
        super.onResume()
        Reminders(this).reconcile(force = false)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 1) {
            Reminders(this).reconcile(force = false)
            channel?.invokeMethod("settingsChanged", null)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        acceptRoute(intent)
        channel?.invokeMethod("routeChanged", null)
    }

    private fun acceptRoute(intent: Intent?) {
        val route = intent?.getStringExtra("moneytrackRoute") ?: return
        intent.removeExtra("moneytrackRoute")
        notificationRoute = route.takeIf { it in setOf("income", "expense", "meal:1", "meal:2", "meal:3") }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
