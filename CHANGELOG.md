# Changelog

## 1.0.0+10 Android test build

- Redesigned Wallets, grouped More menus, Reports (ledger-backed bar and donut charts, spending calendar, and activity drill-downs), and the Add Transaction screen with an integer-minor-unit calculator keypad and receipt attachment.
- Added smart meal notifications (Yes/No/Snooze with Android `RemoteInput` direct cost entry, free-meal support, and safe Undo) and an improved Quick Access notification (`Quick Income`, `Quick Expense`, `Quick Transfer`) backed by a compact `QuickEntryActivity` and PIN/biometric lock enforcement.
- Added editable daily planner tasks, quick expense templates, expanded transaction search (category, note, wallet, amount, and date), enhanced savings goal progress/pace cards, configurable default meal wallet, optional backup reminders, and startup/restore Sinhala language sync.
- Upgraded the database to schema 9 (`planner_tasks`, `expense_templates`, `notification_entries`) with backward-compatible restore support for Builds 7–9 backups, and upgraded GitHub Actions to Node.js 24-compatible actions.

## 1.0.0+9 Android test build

- Added audited bill-payment and split reversals, savings target dates and wallet reservations, a daily planner, monthly spending comparisons and optional budget alerts.
- Added a Planner widget shortcut on wider layouts, English and Sinhala language settings, and localized Material date and time controls.
- Upgraded the database to schema 8. New backups include the added records while restore accepts Builds 7 and 8 backups.
- Added optimized APKs signed with an ephemeral test certificate for fresh installations. The protected permanent-signing step remains separate.

## 1.0.0+8 Android test build

- Added custom category rename and archive, fixed agreed debt interest, and shared-person expense settlements.
- Kept reversed refunds, debt repayments and shared settlements in history while correcting their financial effect.
- Added wallet-filtered food totals, savings movement history and a six-month savings report.
- Added the Food widget shortcut and an Android installer handoff for compatible APKs verified against the GitHub SHA-256 digest and the installed signing certificate.
- Upgraded the database to schema 7 with backward-compatible Build 7 backup restore. Added a manually gated GitHub Release draft workflow.

## 1.0.0+7 Android test build

- Added optional PIN and Android biometric app lock, configurable auto-lock and hidden notification amounts while app lock is enabled.
- Added passphrase-encrypted backup and validated restore for the ledger, receipt photos, appearance preferences and reminder schedules.
- Added wallet name and type editing and compressed expense receipt photos. Schema version 6 keeps existing records and adds receipt storage and a restore settings journal.

## 1.0.0+6 Android test build

- Added principal-only debt tracking and repayments, linked refunds, category splits, and one-off and recurring bills with due reminders.
- Added wallet-filtered spending insights and Android PDF and Excel export.
- Upgraded the database to version 5 with a shared accounting view across reporting and Android summaries.

## 1.0.0+5 Android test build

- Corrected the dashboard hierarchy, action tiles, accent colors and compact balance layout.
- Packaged the owner-supplied icon for Android launchers and the splash screen.
- Added the spending calendar and Android home-screen transaction shortcuts.

## 1.0.0+4 Android test build

- Added custom categories, recurring income and expenses, personal lists, and date-range and daily spending reports.
- Added ABI-aware public release checks and stricter owner-signing checks for package, ABI and version code.

## 1.0.0+3 Android test build

- Refined the dashboard and added savings goals and configurable snooze.
- Added release shrinking, per-ABI size measurement and a protected owner-signing job.

## 1.0.0+2 Android test build

- Added Android reminder scheduling, notification permissions and actions, meal expense entry, history and reports.
- Added an optional quick access notification with financial amount privacy controls.

## 1.0.0+1 under development

- Generated the official Flutter Android scaffold in GitHub Actions.
- Added the SQLite ledger, wallets, transaction editing and undo, dashboard, and basic reports.
- Added Android test builds and regression tests for fixed-precision amounts, transfers and the dashboard.
