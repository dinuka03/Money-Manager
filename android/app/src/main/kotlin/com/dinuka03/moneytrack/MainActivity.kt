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
    private var updates: MethodChannel? = null
    private var verifiedUpdate: VerifiedUpdate? = null
    private var reportExport: ReportExport? = null
    private var protection: AppProtection? = null
    private var securityFiles: SecurityFiles? = null
    private var notificationRoute: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        protection = AppProtection(this, flutterEngine.dartExecutor.binaryMessenger)
        verifiedUpdate = VerifiedUpdate(this) { protection?.authorized() == true }
        securityFiles = SecurityFiles(this, flutterEngine.dartExecutor.binaryMessenger) { protection?.authorized() == true }
        reportExport = ReportExport(this, flutterEngine.dartExecutor.binaryMessenger)
        acceptRoute(intent)
        updates = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "moneytrack/updates")
        updates?.setMethodCallHandler { call, result ->
            when (call.method) {
                "installed" -> {
                    @Suppress("DEPRECATION")
                    val code = packageManager.getPackageInfo(packageName, 0).versionCode
                    result.success(mapOf("code" to code, "abis" to Build.SUPPORTED_ABIS.toList()))
                }
                "installAllowed" -> result.success(verifiedUpdate?.allowed() == true)
                "installSettings" -> {
                    try {
                        verifiedUpdate?.settings()
                        result.success(null)
                    } catch (_: Exception) {
                        result.error("update", "Could not open Android installation settings.", null)
                    }
                }
                "verifyApk" -> verifiedUpdate?.pick(call, result)
                    ?: result.error("update", "Update verification unavailable.", null)
                "launchInstaller" -> verifiedUpdate?.launch(result)
                    ?: result.error("update", "Update installation unavailable.", null)
                "review" -> {
                    val tag = call.arguments as? String
                    if (tag == null || !tag.matches(Regex("v[0-9]+\\.[0-9]+\\.[0-9]+\\+[0-9]+"))) {
                        result.error("release", "Invalid release tag", null)
                    } else {
                        val uri = Uri.Builder().scheme("https").authority("github.com")
                            .appendPath("dinuka03").appendPath("Money-Manager").appendPath("releases")
                            .appendPath("tag").appendPath(tag).build()
                        try {
                            startActivity(Intent(Intent.ACTION_VIEW, uri))
                            result.success(null)
                        } catch (_: android.content.ActivityNotFoundException) {
                            result.error("browser", "No browser available", null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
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
                    "budgetAlertsEnabled" -> result.success(reminders.budgetAlertsEnabled())
                    "setBudgetAlerts" -> {
                        reminders.setBudgetAlerts(call.arguments == true)
                        result.success(null)
                    }
                    "budgetAlerts" -> {
                        reminders.budgetAlerts(call.arguments as Map<*, *>)
                        result.success(null)
                    }
                    "setLang" -> {
                        reminders.setLang((call.arguments as? Int) ?: 0)
                        result.success(null)
                    }
                    "setDefaultMealWallet" -> {
                        val walletId = (call.arguments as? Number)?.toLong() ?: -1L
                        reminders.setDefaultMealWallet(walletId)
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
        protection?.start()
        super.onResume()
        Reminders(this).reconcile(force = false)
    }

    override fun onStop() {
        protection?.stop()
        super.onStop()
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
        notificationRoute = route.takeIf {
            it in setOf("income", "expense", "transfer", "meal:1", "meal:2", "meal:3", "bills", "food-report", "budgets", "planner")
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        securityFiles?.close()
        securityFiles = null
        protection?.close()
        protection = null
        reportExport?.close()
        reportExport = null
        updates?.setMethodCallHandler(null)
        updates = null
        verifiedUpdate = null
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Deprecated("Uses the Storage Access Framework result callback on FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        reportExport?.finish(requestCode, resultCode, data)
        securityFiles?.finish(requestCode, resultCode, data)
        verifiedUpdate?.finish(requestCode, resultCode, data)
    }
}
