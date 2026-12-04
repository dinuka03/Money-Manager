package com.dinuka03.moneytrack

import java.util.Calendar
import java.util.TimeZone
import org.junit.Assert.assertEquals
import org.junit.Test

class ReminderScheduleTest {
    @Test fun snoozeDurationsUseMinutes() {
        assertEquals(listOf(300000L, 600000L, 900000L, 1800000L), listOf(5, 10, 15, 30).map(::snoozeDelayMillis))
    }
    private fun clock(zone: String = "Asia/Colombo") = Calendar.getInstance(TimeZone.getTimeZone(zone))

    private fun time(clock: Calendar, day: Int, hour: Int): Long {
        clock.clear()
        clock.set(2026, Calendar.DECEMBER, day, hour, 0)
        return clock.timeInMillis
    }

    @Test fun beforeScheduledTime() {
        val clock = clock()
        assertEquals(time(clock, 7, 9), nextReminderTime(time(clock, 7, 8), 540, 127, clock))
    }

    @Test fun sameMinuteAdvancesToNextSelectedDay() {
        val clock = clock()
        assertEquals(time(clock, 14, 9), nextReminderTime(time(clock, 7, 9), 540, 1, clock))
    }

    @Test fun changingZoneKeepsTheScheduledLocalHour() {
        val colombo = clock()
        val london = clock("Europe/London")
        assertEquals(time(london, 7, 9), nextReminderTime(time(colombo, 7, 8), 540, 127, london))
    }
}
