# Verification

The cloud suite includes decimal parsing, display, SQLite transfer conservation, deletion and undo, paginated history, a version 1 to version 2 SQLite migration and budget accounting, and a widget smoke test for an empty ledger and the visibility toggle. Actual results are tracked in [development status](DEVELOPMENT_STATUS.md).

On a physical Android phone, verify installation, the launcher and splash, app restart and record persistence, back-dated entries, transfer editing, delete and undo, theme persistence, navigation at large font sizes, and low-storage behavior. Profile a large ledger and test upgrading over a previous signed build before release. Test notification permissions, reboot, time changes and force-stop when reminders are implemented.

For an offline smoke test, enter mock amounts on a fresh test installation. Use LKR 100.00 cash and LKR 50.00 bank opening balances. Record LKR 10.00 cash income, a LKR 25.00 cash-to-bank transfer and a LKR 3.00 bank expense. Expect LKR 85.00 cash, LKR 72.00 bank, LKR 157.00 combined, LKR 10.00 monthly income and LKR 3.00 monthly expenses. Set an LKR 3.75 daily budget and confirm the 80% warning. Delete the expense, undo, and verify the totals persist after restarting the app.

For future reminders, test with notifications allowed and denied on Android 13 and later. Exact alarms require the appropriate access on supported Android versions and can be revoked. Inexact alarms may be delayed by Doze or battery saving. Re-register persisted schedules on reboot and reconcile them when the clock, timezone or permission changes. Android 15 cancels pending intents on force-stop, so test reopening the app and restoring schedules after the user leaves the stopped state.

References [Notification permission](https://developer.android.com/develop/ui/compose/notifications/notification-permission), [alarm scheduling](https://developer.android.com/develop/background-work/services/alarms), and [Android 15 stopped state](https://developer.android.com/about/versions/15/behavior-changes-all#stopped-state).

Build 2 adds automated coverage for meal categorization, report ranges, upcoming-meal selection and Android calendar scheduling. On a phone, use a reminder a few minutes ahead. Verify delivery with the app closed, cold and warm expense navigation, Snooze, Done and Skip, and privacy with the screen locked. Repeat after editing the schedule, rebooting, changing the time zone and revoking exact-alarm access. Verify that only one notification appears per occurrence. Check that the quick notification updates after a ledger change and can be disabled. Android may limit the number of visible notification actions. Tapping a meal notification also opens its expense form.

Build 3 adds savings arithmetic and migration tests, light and dark dashboard palette tests with larger text, and native snooze duration tests. On-device checks should cover both themes on a narrow screen, the balance toggle and transaction editor, all four snooze settings, savings progress, and same-certificate data retention between two owner-signed builds. Measure installed storage, cold startup and RAM on the test device separately from APK download bytes.

Build 4 adds migration, recurring posting and update ABI tests. On a phone, add an income and an expense rule, restart after the due date and verify that each dated occurrence posts once. Stop a rule and check that earlier transactions remain. On both ARM64 and an ARM32-capable device, verify installation of the corresponding compressed, owner-signed release candidate. Repeat an in-place upgrade with existing mock ledger records and compare wallet totals, reminder settings, categories and lists. Check release review on a supported ABI and offline update error handling.

Build 5 renders the dashboard in Flutter tests at 390 logical pixels with normal text and 320 logical pixels with 1.6× text, in both approved palettes. Review the PNG artifact and check the same layouts on actual Android hardware. Verify the icon under the launcher's adaptive and round masks, the splash on Android versions below and above 12, and cold and warm navigation from the home-screen widget. The spending calendar test covers February 29 and different first weekdays.

Build 6 checks debt accounting, linked refunds, atomic split validation, duplicate bill protection, month-end billing, schema v4-to-v5 data retention and workbook encoding. On a phone, record a bill due today, receive or snooze the Payment due dates notification, open Bills from it, and confirm that recording payment advances the occurrence once. Export a filtered report through Android’s document picker, open both file formats and compare totals with the app. Test picker cancellation and a same-certificate upgrade over a populated Build 5 database on a test device.

For Build 7, use mock data on a phone to check PIN setup, incorrect PIN throttling, all auto-lock intervals, process restart, app switching and visibility in recents. On Android 11 or later, enable an enrolled strong biometric and verify the PIN fallback after enrollment changes. Check that protected reminder notifications hide financial amounts.

Create a backup with a wallet, linked financial records, an expense with a receipt, and a custom reminder. Restore the file into a test installation, compare balances and schedules, and open the receipt. Try cancellation, a wrong passphrase, a truncated file, and an interrupted settings restore. Use the same signing certificate when checking an in-place upgrade over a populated Build 6 installation.

## Build 8 physical-device release checklist

Record the APK SHA-256, installed ABI and version code, Android version, device model, and each outcome. Use fictional financial data.

- [ ] Install owner-signed Build 7 on a test profile and upgrade in place to owner-signed Build 8 with the same ABI. Verify the certificate before both installs. Check balances, transaction links, receipt photos, savings goals and reminders after the upgrade.
- [ ] Rename a custom category with a child, check historical grouping, and confirm archived names disappear from new entries. Check existing bills and recurring rules still work.
- [ ] Record borrowed and lent principal and interest. Check income, expenses and wallet balances after payment and reversal. Record partial settlements and a vendor refund on one shared expense, then reverse a settlement and recheck the totals.
- [ ] Compare food and savings totals by wallet, period and goal. Test the Food widget shortcut with Income and Expense in English and Sinhala.
- [ ] Check both themes, regular and large text, icon masks and splash, navigation and forms on a narrow device.
- [ ] Set and change a PIN, reach the retry threshold, wait and unlock, and test each auto-lock interval. Verify privacy in recents, after restart and in notifications.
- [ ] Test strong biometrics on Android 11 or later, PIN fallback without a supported biometric, biometric re-enrollment and cancellation.
- [ ] Restore a backup with receipts, linked records and reminders. Test a Build 7 backup, a wrong passphrase, corrupted and oversized files, picker cancellation and interruption while applying settings. Rejected restores must retain current data.
- [ ] Test the update verifier with wrong digest, package, certificate and ABI, and equal or older version. Check permission denial and cancellation. Confirm Android asks for final installation approval and the same-certificate upgrade preserves data.
- [ ] Check reminder delivery and actions after reboot, time-zone changes and Doze. Measure startup, memory, installed size and battery behavior.

## Build 9 physical-device additions

- [ ] Sign Builds 8 and 9 with the same owner certificate and use one ABI for both. Install Build 8 on a test profile, enter a wallet, linked bill, receipt and reminder, then upgrade with `adb install -r`. Compare balances, records and settings.
- [ ] Reverse and repay the latest scheduled bill. Confirm both attempts appear in history, and the next due date advances once. Reverse a new group of split entries and check all its receipts and linked-record protections.
- [ ] Assign a dated savings goal to a wallet, contribute to it, and check the balance and reservation. Validate monthly comparison, no-spend days, and the planner's due and overdue entries.
- [ ] Enable budget alerts with Android notification permission. Cross 80% and 100%, return to the app several times, and confirm amounts and category names remain private and notifications are deduplicated within the period.
- [ ] Switch System, English and Sinhala, restart, and check normal and large fonts in both themes, date and time controls, and the widget's Plan shortcut at wide and narrow sizes.
- [ ] Back up Build 9 with a reversed payment and a reserved savings goal. Restore with the test passphrase and compare the records. Repeat with a Build 8 backup.
