# Verification

The cloud suite includes decimal parsing, display, SQLite transfer conservation, deletion and undo, paginated history, a version 1 to version 2 SQLite migration and budget accounting, and a widget smoke test for an empty ledger and the visibility toggle. Actual results are tracked in [development status](DEVELOPMENT_STATUS.md).

On a physical Android phone, verify installation, the launcher and splash, app restart and record persistence, back-dated entries, transfer editing, delete and undo, theme persistence, navigation at large font sizes, and low-storage behavior. Profile a large ledger and test upgrading over a previous signed build before release. Test notification permissions, reboot, time changes and force-stop when reminders are implemented.

For future reminders, test with notifications allowed and denied on Android 13 and later. Exact alarms require the appropriate access on supported Android versions and can be revoked. Inexact alarms may be delayed by Doze or battery saving. Re-register persisted schedules on reboot and reconcile them when the clock, timezone or permission changes. Android 15 cancels pending intents on force-stop, so test reopening the app and restoring schedules after the user leaves the stopped state.

References [Notification permission](https://developer.android.com/develop/ui/compose/notifications/notification-permission), [alarm scheduling](https://developer.android.com/develop/background-work/services/alarms), and [Android 15 stopped state](https://developer.android.com/about/versions/15/behavior-changes-all#stopped-state).
