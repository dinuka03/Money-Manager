package com.dinuka03.moneytrack

import java.util.Calendar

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
