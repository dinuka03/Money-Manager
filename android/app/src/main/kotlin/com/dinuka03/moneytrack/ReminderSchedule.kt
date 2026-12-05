package com.dinuka03.moneytrack

import java.util.Calendar

internal const val MAX_MINOR = 999_999_999_999L

internal fun parseMealAmountMinor(raw: String?): Long? {
    val clean = raw?.trim()?.replace(",", "")?.replace(" ", "") ?: return null
    if (clean.isEmpty() || clean.startsWith("-") || clean.startsWith("+")) return null
    val match = Regex("^([0-9]+)(?:\\.([0-9]{1,2}))?$").matchEntire(clean) ?: return null
    val whole = match.groupValues[1].toLongOrNull() ?: return null
    val fracRaw = match.groupValues[2]
    val frac = when (fracRaw.length) {
        0 -> 0L
        1 -> fracRaw.toLong() * 10L
        else -> fracRaw.toLong()
    }
    if (whole > MAX_MINOR / 100L) return null
    val total = whole * 100L + frac
    return if (total in 0L..MAX_MINOR) total else null
}

internal fun parsePositiveMinor(raw: String?): Long? =
    parseMealAmountMinor(raw)?.takeIf { it > 0L }

internal fun mealCategoryForId(id: Int): String? = when (id) {
    1 -> "Food and Drinks / Breakfast"
    2 -> "Food and Drinks / Lunch"
    3 -> "Food and Drinks / Dinner"
    else -> null
}

internal fun notificationOccurrenceKey(prefix: String, id: Int, occurrence: Long): String =
    "$prefix:$id:$occurrence"

internal fun canUseBackgroundNotificationEntry(protectionEnabled: Boolean): Boolean =
    !protectionEnabled

internal fun snoozeDelayMillis(minutes: Int): Long {
    require(minutes in listOf(5, 10, 15, 30))
    return minutes * 60_000L
}

internal fun nextReminderTime(now: Long, minute: Int, days: Int, clock: Calendar = Calendar.getInstance()): Long {
    clock.timeInMillis = now
    // Traverse calendar dates at noon, so a DST adjustment of the requested time never drifts to the next date.
    val date = clock.clone() as Calendar
    date.set(Calendar.HOUR_OF_DAY, 12)
    for (offset in 0..7) {
        if (offset > 0) date.add(Calendar.DAY_OF_YEAR, 1)
        val mondayBasedDay = (date.get(Calendar.DAY_OF_WEEK) + 5) % 7
        if (days and (1 shl mondayBasedDay) == 0) continue
        clock.timeInMillis = date.timeInMillis
        clock.set(Calendar.HOUR_OF_DAY, minute / 60)
        clock.set(Calendar.MINUTE, minute % 60)
        clock.set(Calendar.SECOND, 0)
        clock.set(Calendar.MILLISECOND, 0)
        if (clock.timeInMillis > now) return clock.timeInMillis
    }
    error("Invalid reminder schedule")
}
