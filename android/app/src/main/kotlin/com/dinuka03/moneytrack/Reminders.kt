package com.dinuka03.moneytrack

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.sqlite.SQLiteDatabase
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

private const val BILL_REMINDER_ID = 1_000_000_006
private const val BUDGET_NOTIFICATION_ID = Int.MAX_VALUE - 1

internal class Reminders(context: Context) {
    private val app = context.applicationContext
    private val store = app.getSharedPreferences("moneytrack_reminders", Context.MODE_PRIVATE)
    private val alarms = app.getSystemService(Context.ALARM_SERVICE) as AlarmManager
    private val notifications = app.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    val canNotify: Boolean
        get() = notifications.areNotificationsEnabled() &&
            (Build.VERSION.SDK_INT < 33 || app.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED)

    val canExact: Boolean
        get() = Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()

    private val defaults
        get() = JSONArray().apply {
            put(default(1, "Breakfast", 540))
            put(default(2, "Lunch", 780))
            put(default(3, "Dinner", 1140))
            put(default(4, "Record daily expenses", 1260))
            put(default(5, "Daily financial summary", 1320))
        }

    private fun default(id: Int, title: String, minute: Int) =
        JSONObject().put("id", id).put("title", title).put("minute", minute)
            .put("days", 127).put("enabled", true).put("sound", true).put("vibration", true)

    private fun read(): List<JSONObject> {
        val saved = store.getString("reminders", null)?.let(::JSONArray) ?: defaults
        val rows = (0 until saved.length()).map { saved.getJSONObject(it) }
        return if (rows.any { it.getInt("id") == BILL_REMINDER_ID }) rows
        else rows + default(BILL_REMINDER_ID, "Payment due dates", 540)
    }

    fun state(): Map<String, Any> = mapOf(
        "notifications" to canNotify,
        "exact" to canExact,
        "quick" to store.getBoolean("quick", false),
        "hideAmounts" to store.getBoolean("hideAmounts", true),
        "snoozeMinutes" to store.getInt("snoozeMinutes", 10),
        "reminders" to read().map { reminder ->
            reminder.keys().asSequence().associateWith { reminder.get(it) } +
                ("next" to store.getLong("next:${reminder.getInt("id")}", 0L))
        },
    )

    fun backupSettings(): String = JSONObject()
        .put("rows", JSONArray(read()))
        .put("quick", store.getBoolean("quick", false))
        .put("hideAmounts", store.getBoolean("hideAmounts", true))
        .put("budgetAlerts", budgetAlertsEnabled())
        .put("snooze", store.getInt("snoozeMinutes", 10)).toString()

    fun restoreSettings(payload: String, apply: Boolean) {
        require(payload.length <= 500_000)
        val settings = JSONObject(payload)
        val rows = settings.getJSONArray("rows")
        val snooze = settings.getInt("snooze")
        val quick = settings.getBoolean("quick")
        val hide = settings.getBoolean("hideAmounts")
        val wantsBudgetAlerts = if (settings.has("budgetAlerts")) settings.getBoolean("budgetAlerts") else false
        snoozeDelayMillis(snooze)
        require(rows.length() in 6..3000)
        val ids = mutableSetOf<Int>()
        val clean = JSONArray()
        for (index in 0 until rows.length()) {
            val source = rows.getJSONObject(index)
            val id = source.getInt("id")
            val title = source.getString("title")
            val minute = source.getInt("minute")
            val days = source.getInt("days")
            require(id in 1..(BILL_REMINDER_ID - 2) || id == BILL_REMINDER_ID)
            require(ids.add(id) && title.isNotBlank() && title.length <= 60 && minute in 0..1439 && days in 1..127)
            val row = default(id, title, minute).put("days", days)
            for (key in listOf("enabled", "sound", "vibration")) row.put(key, source.getBoolean(key))
            clean.put(row)
        }
        require(ids.containsAll(listOf(1, 2, 3, 4, 5, BILL_REMINDER_ID)))
        if (!apply) return
        for (row in read()) {
            val id = row.getInt("id")
            existingAlarm(id)?.let { alarms.cancel(it); it.cancel() }
            notifications.cancel(id)
        }
        val nextId = maxOf(6, (ids.filterNot { it == BILL_REMINDER_ID }.maxOrNull() ?: 5) + 1)
        check(nextId < BILL_REMINDER_ID)
        check(store.edit().clear().putString("reminders", clean.toString()).putInt("nextId", nextId)
            .putBoolean("quick", quick).putBoolean("hideAmounts", hide).putInt("snoozeMinutes", snooze)
            .putBoolean("budgetAlerts", wantsBudgetAlerts).commit())
        notifications.cancel(BUDGET_NOTIFICATION_ID)
        reconcile()
    }

    fun save(values: Map<*, *>) {
        val existing = read()
        val requestedId = values["id"] as? Int ?: 0
        val original = existing.firstOrNull { it.getInt("id") == requestedId }
        require(requestedId == 0 || original != null)
        val id = if (requestedId == 0) store.getInt("nextId", 6) else requestedId
        val title = (values["title"] as String).trim()
        val minute = values["minute"] as Int
        val days = values["days"] as Int
        require(title.isNotBlank() && title.length <= 60 && minute in 0..1439 && days in 1..127)
        val row = default(id, title, minute).put("days", days)
        for (key in listOf("enabled", "sound", "vibration")) row.put(key, values[key] as Boolean)
        val updated = existing.filterNot { it.getInt("id") == id } + row
        check(store.edit().putString("reminders", JSONArray(updated.sortedBy { it.getInt("id") }).toString())
            .putInt("nextId", if (requestedId == 0) id + 1 else store.getInt("nextId", 6))
            .remove("snooze:$id").remove("shown:$id").commit())
        notifications.cancel(id)
        schedule(row)
    }

    fun quick(enabled: Boolean, hideAmounts: Boolean) {
        val privacyChanged = store.getBoolean("hideAmounts", true) != hideAmounts
        check(store.edit().putBoolean("quick", enabled).putBoolean("hideAmounts", hideAmounts).commit())
        if (privacyChanged) notifications.cancel(5)
        refreshQuick()
    }

    fun setSnooze(minutes: Int) {
        snoozeDelayMillis(minutes)
        check(store.edit().putInt("snoozeMinutes", minutes).commit())
    }

    fun reconcile(force: Boolean = true) {
        read().forEach { row ->
            val id = row.getInt("id")
            if (force || !canNotify || !row.getBoolean("enabled") ||
                existingAlarm(id) == null || store.getLong("next:$id", 0L) <= 0L || store.getBoolean("exact:$id", false) != canExact) {
                schedule(row)
            }
        }
        refreshQuick()
    }

    private fun schedule(row: JSONObject) {
        val id = row.getInt("id")
        if (!row.getBoolean("enabled") || !canNotify) {
            existingAlarm(id)?.let { alarms.cancel(it); it.cancel() }
            store.edit().remove("next:$id").apply()
            notifications.cancel(id)
            return
        }
        val now = System.currentTimeMillis()
        val snoozed = store.getLong("snooze:$id", 0L)
        val next = if (snoozed > 0L) maxOf(now + 1000, snoozed) else
            nextReminderTime(now, row.getInt("minute"), row.getInt("days"))
        check(store.edit().putLong("next:$id", next).putBoolean("exact:$id", canExact).commit())
        val delivery = broadcast("ring", id, next)
        if (canExact) {
            try {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, delivery)
                return
            } catch (_: SecurityException) {
                // Permission can change between checking and requesting the alarm.
            }
        }
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, delivery)
    }

    private fun broadcast(action: String, id: Int, occurrence: Long = 0L): PendingIntent =
        PendingIntent.getBroadcast(
            app, id, Intent(app, ReminderReceiver::class.java).setAction(action)
                .putExtra("id", id).putExtra("occurrence", occurrence),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun existingAlarm(id: Int): PendingIntent? = PendingIntent.getBroadcast(
        app, id, Intent(app, ReminderReceiver::class.java).setAction("ring"),
        PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun open(route: String): PendingIntent = moneyTrackRoute(app, route)

    fun handle(intent: Intent) {
        val id = intent.getIntExtra("id", -1)
        val occurrence = intent.getLongExtra("occurrence", 0L)
        val row = read().firstOrNull { it.getInt("id") == id && it.getBoolean("enabled") } ?: return
        if (occurrence <= 0L) return
        when (val action = intent.action) {
            "ring" -> {
                if (store.getLong("next:$id", 0L) != occurrence || occurrence > System.currentTimeMillis()) return
                check(store.edit().remove("snooze:$id").putLong("shown:$id", occurrence).commit())
                schedule(row)
                if (canNotify) post(row, occurrence)
                refreshQuick()
            }
            "snooze", "done", "skip" -> {
                if (store.getLong("shown:$id", 0L) != occurrence) return
                val edit = store.edit().remove("shown:$id")
                if (action == "snooze") edit.putLong("snooze:$id", System.currentTimeMillis() + snoozeDelayMillis(store.getInt("snoozeMinutes", 10)))
                else edit.putString("lastAction:$id", action.orEmpty())
                check(edit.commit())
                notifications.cancel(id)
                if (action == "snooze") schedule(row)
            }
        }
    }

    private fun builder(channel: String, sound: Boolean, vibration: Boolean, importance: Int): Notification.Builder {
        val notification = if (Build.VERSION.SDK_INT >= 26) {
            val settings = NotificationChannel(channel, if (channel == "quick") "Quick access" else
                "Reminders · ${if (sound) "Sound" else "Silent"} · ${if (vibration) "Vibration" else "No vibration"}", importance)
            if (!sound) settings.setSound(null, null)
            settings.enableVibration(vibration)
            notifications.createNotificationChannel(settings)
            Notification.Builder(app, channel)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(app).setDefaults(
                (if (sound) Notification.DEFAULT_SOUND else 0) or
                    (if (vibration) Notification.DEFAULT_VIBRATE else 0),
            )
        }
        return notification.setSmallIcon(android.R.drawable.ic_popup_reminder)
    }

    private fun action(label: String, pending: PendingIntent): Notification.Action =
        Notification.Action.Builder(android.graphics.drawable.Icon.createWithResource(app, android.R.drawable.ic_popup_reminder), label, pending).build()

    private fun post(row: JSONObject, occurrence: Long) {
        val id = row.getInt("id")
        val sound = row.getBoolean("sound")
        val vibration = row.getBoolean("vibration")
        val dueCount = if (id == BILL_REMINDER_ID) dueBillCount() else 0L
        if (id == BILL_REMINDER_ID && dueCount == 0L) return
        val note = when (id) {
            in 1..3 -> "Log your meal expense."
            4 -> "Record what you spent today."
            5 -> if (store.getBoolean("hideAmounts", true) || protectionEnabled(app)) "Open MoneyTrack to review today’s totals." else totals(true)
            BILL_REMINDER_ID -> if (dueCount == 1L) "One payment is due or overdue." else "$dueCount payments are due or overdue."
            else -> "Scheduled reminder"
        }
        val entry = if (id in 1..3) "meal:$id" else "expense"
        val notification = builder("reminder-$sound-$vibration", sound, vibration, NotificationManager.IMPORTANCE_DEFAULT)
            .setContentTitle(row.getString("title")).setContentText(note)
            .setContentIntent(open(when (id) { 5 -> "open"; BILL_REMINDER_ID -> "bills"; else -> entry }))
            .setVisibility(Notification.VISIBILITY_PRIVATE).setAutoCancel(true)
            .addAction(action("Snooze ${store.getInt("snoozeMinutes", 10)} min", broadcast("snooze", id, occurrence)))
            .addAction(action("Done", broadcast("done", id, occurrence)))
            .addAction(action("Skip", broadcast("skip", id, occurrence)))
        if (id in 1..4) notification.addAction(action("Add expense", open(entry)))
        notifications.notify(id, notification.build())
    }

    fun hideProtectedAmounts() {
        notifications.cancel(5)
        refreshQuick()
    }

    fun refreshQuick() {
        val id = Int.MAX_VALUE
        if (!canNotify || !store.getBoolean("quick", false)) {
            notifications.cancel(id)
            return
        }
        val hidden = store.getBoolean("hideAmounts", true) || protectionEnabled(app)
        val text = if (hidden) "Open MoneyTrack or record a transaction." else totals(false)
        notifications.notify(id, builder("quick", false, false, NotificationManager.IMPORTANCE_LOW)
            .setContentTitle("MoneyTrack").setContentText(text).setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(open("open")).setOngoing(true).setOnlyAlertOnce(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .addAction(action("Add income", open("income")))
            .addAction(action("Add expense", open("expense"))).build())
    }

    fun budgetAlertsEnabled(): Boolean = store.getBoolean("budgetAlerts", false)

    fun setBudgetAlerts(enabled: Boolean) {
        check(store.edit().putBoolean("budgetAlerts", enabled).commit())
        if (!enabled) notifications.cancel(BUDGET_NOTIFICATION_ID)
    }

    fun budgetAlerts(values: Map<*, *>) {
        if (!budgetAlertsEnabled() || !canNotify) return
        val edit = store.edit()
        var advance = 0
        for (period in listOf("daily", "weekly", "monthly")) {
            val value = values[period] as? Map<*, *> ?: continue
            val level = value["level"] as? Int ?: continue
            val start = value["start"] as? String ?: continue
            if (level !in 1..2 || !start.matches(Regex("[0-9]{4}-[0-9]{2}-[0-9]{2}"))) continue
            val previous = store.getString("budgetAlert:$period", null)
            if (previous == "$start:2" || previous == "$start:$level") continue
            edit.putString("budgetAlert:$period", "$start:$level")
            advance = maxOf(advance, level)
        }
        if (advance == 0) return
        check(edit.commit())
        notifications.notify(BUDGET_NOTIFICATION_ID, builder("budget-alerts", false, false, NotificationManager.IMPORTANCE_DEFAULT)
            .setContentTitle(app.getString(R.string.moneytrack_budget_alert))
            .setContentText(app.getString(if (advance == 2) R.string.moneytrack_budget_reached else R.string.moneytrack_budget_near))
            .setContentIntent(open("budgets")).setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(true).build())
    }

    private fun dueBillCount(): Long = try {
        val day = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        SQLiteDatabase.openDatabase(app.getDatabasePath("moneytrack.db").path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
            db.rawQuery("SELECT COUNT(*) FROM bills WHERE active = 1 AND next_due <= ?", arrayOf(day)).use { cursor ->
                cursor.moveToFirst()
                cursor.getLong(0)
            }
        }
    } catch (_: android.database.sqlite.SQLiteException) {
        0L
    }

    private fun totals(summary: Boolean): String {
        val file = app.getDatabasePath("moneytrack.db")
        if (!file.isFile) return "Open MoneyTrack to view your ledger."
        val day = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val start = day.timeInMillis
        day.add(Calendar.DAY_OF_YEAR, 1)
        val end = day.timeInMillis
        return try {
            SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
                val hasView = db.rawQuery("SELECT 1 FROM sqlite_master WHERE type = 'view' AND name = 'money_activity'", null)
                    .use { it.moveToFirst() }
                val activity = if (hasView) "money_activity" else "entries"
                val change = if (hasView) "CASE WHEN kind <> 'transfer' THEN wallet_delta ELSE 0 END"
                    else "CASE kind WHEN 'income' THEN amount WHEN 'expense' THEN -amount ELSE 0 END"
                db.rawQuery("""
                    SELECT COALESCE(SUM(CASE WHEN kind = 'income' THEN amount END), 0),
                           COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount END), 0)
                    FROM $activity WHERE occurred >= ? AND occurred < ?
                """.trimIndent(), arrayOf(start.toString(), end.toString())).use { cursor ->
                    cursor.moveToFirst()
                    val income = cursor.getLong(0)
                    val expense = cursor.getLong(1)
                    if (summary) "Income ${money(income)} · Expenses ${money(expense)}"
                    else {
                        val balance = db.rawQuery("""
                            SELECT COALESCE((SELECT SUM(opening) FROM wallets), 0) +
                                   COALESCE(SUM($change), 0)
                            FROM $activity
                        """.trimIndent(), null).use { result -> result.moveToFirst(); result.getLong(0) }
                        val limit = db.rawQuery("SELECT amount FROM budgets WHERE period = 'daily' AND category = ''", null)
                            .use { result -> if (result.moveToFirst()) result.getLong(0) else null }
                        "Balance ${money(balance)} · Today’s expenses ${money(expense)}" +
                            if (limit == null) "" else " · Daily budget left ${money(limit - expense)}"
                    }
                }
            }
        } catch (_: android.database.sqlite.SQLiteException) {
            "Open MoneyTrack to view your ledger."
        }
    }

    private fun money(minor: Long): String =
        "${if (minor < 0) "-" else ""}Rs. ${kotlin.math.abs(minor / 100)}.${kotlin.math.abs(minor % 100).toString().padStart(2, '0')}"
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val reminders = Reminders(context)
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_TIME_CHANGED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED -> reminders.reconcile()
            else -> reminders.handle(intent)
        }
    }
}
