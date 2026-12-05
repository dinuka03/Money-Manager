package com.dinuka03.moneytrack

import java.util.Calendar
import java.util.TimeZone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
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

    @Test fun mealAmountValidationAllowsZeroAndRejectsInvalid() {
        assertEquals(0L, parseMealAmountMinor("0"))
        assertEquals(0L, parseMealAmountMinor("0.00"))
        assertEquals(12550L, parseMealAmountMinor("125.5"))
        assertEquals(125000L, parseMealAmountMinor("1,250.00"))
        assertNull(parseMealAmountMinor("-50"))
        assertNull(parseMealAmountMinor("12.345"))
        assertNull(parseMealAmountMinor("abc"))
        assertNull(parseMealAmountMinor(""))
        assertNull(parseMealAmountMinor("10000000000.00"))
    }

    @Test fun positiveAmountRejectsZero() {
        assertNull(parsePositiveMinor("0"))
        assertNull(parsePositiveMinor("0.00"))
        assertEquals(1L, parsePositiveMinor("0.01"))
    }

    @Test fun mealCategoriesAndOccurrenceKeys() {
        assertEquals("Food and Drinks / Breakfast", mealCategoryForId(1))
        assertEquals("Food and Drinks / Lunch", mealCategoryForId(2))
        assertEquals("Food and Drinks / Dinner", mealCategoryForId(3))
        assertNull(mealCategoryForId(4))
        assertEquals("meal:1:1700000000", notificationOccurrenceKey("meal", 1, 1700000000L))
    }

    @Test fun backgroundEntryRequiresUnlockedApp() {
        assertTrue(canUseBackgroundNotificationEntry(protectionEnabled = false))
        assertFalse(canUseBackgroundNotificationEntry(protectionEnabled = true))
    }
}
