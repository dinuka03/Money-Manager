# Verification

The cloud suite includes decimal parsing, display, SQLite transfer conservation, deletion and undo, paginated history, a version 1 to version 2 SQLite migration and budget accounting, and a widget smoke test for an empty ledger and the visibility toggle. Actual results are tracked in [development status](DEVELOPMENT_STATUS.md).

On a physical Android phone, verify installation, the launcher and splash, app restart and record persistence, back-dated entries, transfer editing, delete and undo, theme persistence, navigation at large font sizes, and low-storage behavior. Profile a large ledger and test upgrading over a previous signed build before release. Test notification permissions, reboot, time changes and force-stop when reminders are implemented.

For an offline smoke test, enter mock amounts on a fresh test installation. Use LKR 100.00 cash and LKR 50.00 bank opening balances. Record LKR 10.00 cash income, a LKR 25.00 cash-to-bank transfer and a LKR 3.00 bank expense. Expect LKR 85.00 cash, LKR 72.00 bank, LKR 157.00 combined, LKR 10.00 monthly income and LKR 3.00 monthly expenses. Set an LKR 3.75 daily budget and confirm the 80% warning. Delete the expense, undo, and verify the totals persist after restarting the app.

For future reminders, test with notifications allowed and denied on Android 13 and later. Exact alarms require the appropriate access on supported Android versions and can be revoked. Inexact alarms may be delayed by Doze or battery saving. Re-register persisted schedules on reboot and reconcile them when the clock, timezone or permission changes. Android 15 cancels pending intents on force-stop, so test reopening the app and restoring schedules after the user leaves the stopped state.

References [Notification permission](https://developer.android.com/develop/ui/compose/notifications/notification-permission), [alarm scheduling](https://developer.android.com/develop/background-work/services/alarms), and [Android 15 stopped state](https://developer.android.com/about/versions/15/behavior-changes-all#stopped-state).
