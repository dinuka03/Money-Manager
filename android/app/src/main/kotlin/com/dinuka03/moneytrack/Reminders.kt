package com.dinuka03.moneytrack

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.RemoteInput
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
private const val BACKUP_REMINDER_ID = 1_000_000_007
private const val BUDGET_NOTIFICATION_ID = Int.MAX_VALUE - 1
private const val KEY_MEAL_AMOUNT = "meal_amount"
private const val KEY_QUICK_AMOUNT = "quick_amount"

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
        val withBill = if (rows.any { it.getInt("id") == BILL_REMINDER_ID }) rows
        else rows + default(BILL_REMINDER_ID, "Payment due dates", 540)
        return if (withBill.any { it.getInt("id") == BACKUP_REMINDER_ID }) withBill
        else withBill + default(BACKUP_REMINDER_ID, "Encrypted backup reminder", 1200).put("enabled", false).put("days", 64)
    }

    fun isSinhala(): Boolean = when (store.getInt("lang", 0)) {
        1 -> false
        2 -> true
        else -> Locale.getDefault().language == "si"
    }

    fun setLang(lang: Int) {
        check(store.edit().putInt("lang", lang.coerceIn(0, 2)).commit())
        refreshQuick()
    }

    fun defaultMealWalletId(): Long = store.getLong("defaultMealWallet", -1L)

    fun setDefaultMealWallet(walletId: Long) {
        check(store.edit().putLong("defaultMealWallet", walletId).commit())
    }

    fun mealTitle(id: Int): String {
        val si = isSinhala()
        return when (id) {
            1 -> if (si) "උදෑසන ආහාරය" else "Breakfast"
            2 -> if (si) "දිවා ආහාරය" else "Lunch"
            3 -> if (si) "රාත්‍රී ආහාරය" else "Dinner"
            else -> if (si) "ආහාරය" else "Meal"
        }
    }

    fun state(): Map<String, Any> = mapOf(
        "notifications" to canNotify,
        "exact" to canExact,
        "quick" to store.getBoolean("quick", false),
        "hideAmounts" to store.getBoolean("hideAmounts", true),
        "snoozeMinutes" to store.getInt("snoozeMinutes", 10),
        "budgetAlerts" to budgetAlertsEnabled(),
        "defaultMealWallet" to defaultMealWalletId(),
        "lang" to store.getInt("lang", 0),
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
            require(id in 1..(BILL_REMINDER_ID - 2) || id == BILL_REMINDER_ID || id == BACKUP_REMINDER_ID)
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
        val nextId = maxOf(6, (ids.filterNot { it == BILL_REMINDER_ID || it == BACKUP_REMINDER_ID }.maxOrNull() ?: 5) + 1)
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

    private fun broadcast(action: String, id: Int, occurrence: Long = 0L, mutable: Boolean = false, extraKey: String? = null): PendingIntent {
        val intent = Intent(app, ReminderReceiver::class.java).setAction(action)
            .putExtra("id", id).putExtra("occurrence", occurrence)
        if (extraKey != null) intent.putExtra("occurrenceKey", extraKey)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (mutable && Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else PendingIntent.FLAG_IMMUTABLE)
        return PendingIntent.getBroadcast(app, id * 31 + action.hashCode(), intent, flags)
    }

    private fun existingAlarm(id: Int): PendingIntent? = PendingIntent.getBroadcast(
        app, id * 31 + "ring".hashCode(), Intent(app, ReminderReceiver::class.java).setAction("ring"),
        PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun open(route: String): PendingIntent = moneyTrackRoute(app, route)

    private fun quickEntry(route: String): PendingIntent {
        if (!canUseBackgroundNotificationEntry(protectionEnabled(app))) return open(route)
        return PendingIntent.getActivity(
            app,
            route.hashCode(),
            Intent(app, QuickEntryActivity::class.java)
                .setAction("com.dinuka03.moneytrack.QUICK.$route")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                .putExtra("moneytrackRoute", route),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun handle(intent: Intent) {
        val action = intent.action ?: return
        if (action == "undo_entry") {
            val key = intent.getStringExtra("occurrenceKey") ?: return
            val id = intent.getIntExtra("id", 900_001)
            NotificationLedger.undoNotificationEntry(app, key)
            notifications.cancel(id)
            refreshQuick()
            return
        }
        if (action == "quick_income" || action == "quick_expense") {
            if (!canUseBackgroundNotificationEntry(protectionEnabled(app))) return
            val raw = RemoteInput.getResultsFromIntent(intent)?.getCharSequence(KEY_QUICK_AMOUNT)?.toString()
            val amount = parsePositiveMinor(raw)
            val kind = if (action == "quick_income") "income" else "expense"
            if (amount == null) {
                refreshQuick()
                return
            }
            val wallet = NotificationLedger.resolveWallet(app, defaultMealWalletId()) ?: return
            val cat = if (kind == "income") "Other Income" else "Other Expenses"
            val key = notificationOccurrenceKey("quick", if (kind == "income") 1 else 2, System.currentTimeMillis())
            val result = NotificationLedger.saveQuickTransaction(
                context = app,
                kind = kind,
                walletId = wallet.first,
                targetWalletId = null,
                amountMinor = amount,
                category = cat,
                note = "",
                occurrenceKey = key,
            )
            refreshQuick()
            if (result is NotificationSaveResult.Saved) {
                val si = isSinhala()
                val title = if (kind == "income") (if (si) "ආදායම" else "Income") else (if (si) "වියදම" else "Expense")
                postSavedConfirmation(900_002, title, amount, key)
            }
            return
        }
        val id = intent.getIntExtra("id", -1)
        val occurrence = intent.getLongExtra("occurrence", 0L)
        val row = read().firstOrNull { it.getInt("id") == id && it.getBoolean("enabled") } ?: return
        if (occurrence <= 0L) return
        when (action) {
            "ring" -> {
                if (store.getLong("next:$id", 0L) != occurrence || occurrence > System.currentTimeMillis()) return
                check(store.edit().remove("snooze:$id").putLong("shown:$id", occurrence).commit())
                schedule(row)
                if (canNotify) post(row, occurrence)
                refreshQuick()
            }
            "meal_yes" -> {
                if (id !in 1..3 || store.getLong("shown:$id", 0L) != occurrence) return
                if (!canUseBackgroundNotificationEntry(protectionEnabled(app))) return
                if (canNotify) postMealAmountPrompt(row, occurrence)
            }
            "meal_amount" -> {
                if (id !in 1..3 || store.getLong("shown:$id", 0L) != occurrence) return
                if (!canUseBackgroundNotificationEntry(protectionEnabled(app))) return
                val raw = RemoteInput.getResultsFromIntent(intent)?.getCharSequence(KEY_MEAL_AMOUNT)?.toString()
                val amount = parseMealAmountMinor(raw)
                val si = isSinhala()
                if (amount == null) {
                    postErrorFallback(id, mealTitle(id), if (si) "වලංගු මුදලක් ඇතුළත් කරන්න" else "Invalid amount. Tap to enter in form.", "meal:$id")
                    return
                }
                val result = NotificationLedger.saveMealFromNotification(
                    context = app,
                    mealId = id,
                    occurrence = occurrence,
                    amountMinor = amount,
                    preferredWalletId = defaultMealWalletId(),
                    noteLabel = mealTitle(id),
                )
                when (result) {
                    is NotificationSaveResult.Saved -> {
                        check(store.edit().remove("shown:$id").putString("lastAction:$id", "done").commit())
                        notifications.cancel(id)
                        refreshQuick()
                        postSavedConfirmation(
                            notificationId = id + 100,
                            title = mealTitle(id),
                            amountMinor = amount,
                            occurrenceKey = notificationOccurrenceKey("meal", id, occurrence),
                        )
                    }
                    NotificationSaveResult.SavedFree -> {
                        check(store.edit().remove("shown:$id").putString("lastAction:$id", "free").commit())
                        notifications.cancel(id)
                        postSavedConfirmation(
                            notificationId = id + 100,
                            title = mealTitle(id),
                            amountMinor = 0L,
                            occurrenceKey = notificationOccurrenceKey("meal", id, occurrence),
                        )
                    }
                    NotificationSaveResult.Duplicate -> {
                        check(store.edit().remove("shown:$id").commit())
                        notifications.cancel(id)
                    }
                    NotificationSaveResult.MissingWallet, NotificationSaveResult.Failed -> {
                        postErrorFallback(id, mealTitle(id), if (si) "සුරැකීමට නොහැකි විය. පෝරමය විවෘත කරන්න." else "Could not save. Tap to open form.", "meal:$id")
                    }
                }
            }
            "snooze", "done", "skip" -> {
                if (store.getLong("shown:$id", 0L) != occurrence) return
                val edit = store.edit().remove("shown:$id")
                if (action == "snooze") edit.putLong("snooze:$id", System.currentTimeMillis() + snoozeDelayMillis(store.getInt("snoozeMinutes", 10)))
                else edit.putString("lastAction:$id", action)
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
        val si = isSinhala()
        val dueCount = if (id == BILL_REMINDER_ID) dueBillCount() else 0L
        if (id == BILL_REMINDER_ID && dueCount == 0L) return
        val title = when (id) {
            in 1..3 -> mealTitle(id)
            4 -> if (si) "දෛනික වියදම් සටහන් කරන්න" else row.getString("title")
            5 -> if (si) "දෛනික මූල්‍ය සාරාංශය" else row.getString("title")
            BILL_REMINDER_ID -> if (si) "ගෙවීම් නියමිත දින" else row.getString("title")
            BACKUP_REMINDER_ID -> if (si) "සංකේතනය කළ උපස්ථ සිහිකැඳවීම" else row.getString("title")
            else -> row.getString("title")
        }
        val snoozeMins = store.getInt("snoozeMinutes", 10)
        val snoozeLabel = if (si) "මිනි. $snoozeMins කල් දමන්න" else "Snooze $snoozeMins min"
        if (id in 1..3) {
            val question = if (si) "ඔබ $title ගත්තාද?" else "Did you have $title?"
            val locked = protectionEnabled(app)
            val yesIntent = if (locked) open("meal:$id") else broadcast("meal_yes", id, occurrence)
            val notification = builder("reminder-$sound-$vibration", sound, vibration, NotificationManager.IMPORTANCE_DEFAULT)
                .setContentTitle(title).setContentText(question)
                .setContentIntent(quickEntry("meal:$id"))
                .setVisibility(Notification.VISIBILITY_PRIVATE).setAutoCancel(true)
                .addAction(action(if (si) "ඔව්" else "Yes", yesIntent))
                .addAction(action(if (si) "නැත" else "No", broadcast("skip", id, occurrence)))
                .addAction(action(snoozeLabel, broadcast("snooze", id, occurrence)))
            notifications.notify(id, notification.build())
            return
        }
        val note = when (id) {
            4 -> if (si) "අද ඔබ වියදම් කළ දේ සටහන් කරන්න." else "Record what you spent today."
            5 -> if (store.getBoolean("hideAmounts", true) || protectionEnabled(app))
                (if (si) "අද දින එකතුව බැලීමට MoneyTrack විවෘත කරන්න." else "Open MoneyTrack to review today’s totals.")
            else totals(true)
            BILL_REMINDER_ID -> if (si) "$dueCount ගෙවීම් නියමිත හෝ ප්‍රමාද වී ඇත." else if (dueCount == 1L) "One payment is due or overdue." else "$dueCount payments are due or overdue."
            BACKUP_REMINDER_ID -> if (si) "ඔබේ මූල්‍ය දත්ත ආරක්ෂිතව උපස්ථ කරන්න." else "Create an encrypted backup of your records."
            else -> if (si) "සැලසුම් කළ සිහිකැඳවීම" else "Scheduled reminder"
        }
        val entry = "expense"
        val notification = builder("reminder-$sound-$vibration", sound, vibration, NotificationManager.IMPORTANCE_DEFAULT)
            .setContentTitle(title).setContentText(note)
            .setContentIntent(open(when (id) { 5 -> "open"; BILL_REMINDER_ID -> "bills"; BACKUP_REMINDER_ID -> "open"; else -> entry }))
            .setVisibility(Notification.VISIBILITY_PRIVATE).setAutoCancel(true)
            .addAction(action(snoozeLabel, broadcast("snooze", id, occurrence)))
            .addAction(action(if (si) "අවසන්" else "Done", broadcast("done", id, occurrence)))
            .addAction(action(if (si) "මඟ හරින්න" else "Skip", broadcast("skip", id, occurrence)))
        if (id == 4) notification.addAction(action(if (si) "වියදමක් එක් කරන්න" else "Add expense", quickEntry(entry)))
        notifications.notify(id, notification.build())
    }

    private fun postMealAmountPrompt(row: JSONObject, occurrence: Long) {
        val id = row.getInt("id")
        val si = isSinhala()
        val title = mealTitle(id)
        val prompt = if (si) "$title සඳහා කොපමණ වැය වුණාද?" else "How much did $title cost?"
        val remoteInput = RemoteInput.Builder(KEY_MEAL_AMOUNT)
            .setLabel(if (si) "මුදල (නොමිලේ නම් 0)" else "Amount (0 for free)")
            .build()
        val replyAction = Notification.Action.Builder(
            android.graphics.drawable.Icon.createWithResource(app, android.R.drawable.ic_popup_reminder),
            if (si) "මුදල ඇතුළත් කරන්න" else "Enter amount",
            broadcast("meal_amount", id, occurrence, mutable = true),
        ).addRemoteInput(remoteInput).build()
        val notification = builder("reminder-false-false", false, false, NotificationManager.IMPORTANCE_DEFAULT)
            .setContentTitle(title)
            .setContentText(prompt)
            .setContentIntent(quickEntry("meal:$id"))
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(true)
            .addAction(replyAction)
            .addAction(action(if (si) "පෝරමය විවෘත කරන්න" else "Open form", quickEntry("meal:$id")))
            .build()
        notifications.notify(id, notification)
    }

    fun postSavedConfirmation(notificationId: Int, title: String, amountMinor: Long, occurrenceKey: String) {
        if (!canNotify) return
        val si = isSinhala()
        val text = if (amountMinor == 0L) {
            if (si) "$title සටහන් කළා (නොමිලේ)" else "$title recorded (Free)"
        } else {
            if (si) "$title සඳහා ${money(amountMinor)} සුරකින ලදී" else "Saved ${money(amountMinor)} for $title"
        }
        val undoPending = broadcast("undo_entry", notificationId, extraKey = occurrenceKey)
        val notification = builder("reminder-false-false", false, false, NotificationManager.IMPORTANCE_LOW)
            .setContentTitle(if (si) "සුරකින ලදී" else "Saved")
            .setContentText(text)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(true)
            .addAction(action(if (si) "පෙර පරිදි" else "Undo", undoPending))
            .build()
        notifications.notify(notificationId, notification)
    }

    private fun postErrorFallback(notificationId: Int, title: String, message: String, route: String) {
        if (!canNotify) return
        val notification = builder("reminder-false-false", false, false, NotificationManager.IMPORTANCE_DEFAULT)
            .setContentTitle(title)
            .setContentText(message)
            .setContentIntent(quickEntry(route))
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(true)
            .build()
        notifications.notify(notificationId, notification)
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
        val si = isSinhala()
        val locked = protectionEnabled(app)
        val hidden = store.getBoolean("hideAmounts", true) || locked
        val text = if (hidden) (if (si) "MoneyTrack විවෘත කරන්න හෝ ගනුදෙනුවක් සටහන් කරන්න." else "Open MoneyTrack or record a transaction.") else totals(false)
        val builder = builder("quick", false, false, NotificationManager.IMPORTANCE_LOW)
            .setContentTitle("MoneyTrack").setContentText(text).setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(open("open")).setOngoing(true).setOnlyAlertOnce(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
        if (locked) {
            builder
                .addAction(action(if (si) "ආදායම" else "Quick Income", open("income")))
                .addAction(action(if (si) "වියදම" else "Quick Expense", open("expense")))
                .addAction(action(if (si) "හුවමාරුව" else "Quick Transfer", open("transfer")))
        } else {
            val incomeInput = RemoteInput.Builder(KEY_QUICK_AMOUNT)
                .setLabel(if (si) "ආදායම් මුදල" else "Income amount").build()
            val expenseInput = RemoteInput.Builder(KEY_QUICK_AMOUNT)
                .setLabel(if (si) "වියදම් මුදල" else "Expense amount").build()
            builder
                .addAction(
                    Notification.Action.Builder(
                        android.graphics.drawable.Icon.createWithResource(app, android.R.drawable.ic_popup_reminder),
                        if (si) "ආදායම" else "Quick Income",
                        broadcast("quick_income", 901, mutable = true),
                    ).addRemoteInput(incomeInput).build(),
                )
                .addAction(
                    Notification.Action.Builder(
                        android.graphics.drawable.Icon.createWithResource(app, android.R.drawable.ic_popup_reminder),
                        if (si) "වියදම" else "Quick Expense",
                        broadcast("quick_expense", 902, mutable = true),
                    ).addRemoteInput(expenseInput).build(),
                )
                .addAction(action(if (si) "හුවමාරුව" else "Quick Transfer", quickEntry("transfer")))
        }
        notifications.notify(id, builder.build())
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
