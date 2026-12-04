# Feature checklist

## Available in the development build

- Local cash and bank wallets with opening balances.
- Income, expenses and transfers with built-in categories, notes and dates.
- Edit and delete recent transactions with immediate undo.
- Paginated transaction history with category and note search and filters for dates, wallets and types.
- Daily, weekly and monthly spending limits, including category-level limits, remaining allowance and in-app 80% and 100% warnings.
- Balance visibility, monthly income and expense totals, and a seven-day expense chart.
- Persistent Light, Dark and System themes, Green, Blue and Gold accents, and Reduce Motion.
- Approved original Android launcher artwork with adaptive, legacy and round resources, and a branded launch splash.

## Pending

- Planning, limits and no-spend days.
- Savings target dates, wallet-linked savings reservations, budget notifications and monthly budget comparisons.
- Hardware verification of reminder delivery, scheduling, actions and home-screen shortcuts.
- Daily planner, suggestions, shortcuts and duplicate detection beyond recurring entries and bill payments.
- Complete English and Sinhala app localization, bundled fonts, production signing and release.
- On-device verification of APK update installation, backup and security controls.
- Bill payment and historical category-split reversals. Build 8 supports refund, principal, interest and shared-settlement reversals.
- Additional widget capabilities beyond balances-free shortcuts still need a design and on-device verification.

## Verified in Android test build 2

- Breakfast at 09:00, lunch at 13:00, dinner at 19:00, expense logging at 21:00 and the financial summary at 22:00. Users can create reminders and edit their time, weekdays, enabled state, sound and vibration.
- Android permissions and exact alarm settings, inexact fallback, clock/time-zone and reboot reconciliation, stable alarm identities, Snooze for 10 minutes, Done, Skip and meal-prefilled expense entry.
- Weekly and monthly meal expense totals and filtered meal history.
- Optional quick access notification with income and expense shortcuts, privacy settings shared with the financial summary, and balance, daily expenses and budget remaining when amounts are enabled.

## Build 3 implementation

- Refined dashboard branding and combined balance card, compact actions and chart, green center Add button, and Rs. amounts.
- Savings goals with progress, contributions and withdrawals independent of wallet totals.
- Configurable snooze durations of 5, 10, 15 and 30 minutes.

## Build 4 implementation

- Persistent custom income and expense categories with one level of subcategories.
- Weekly and monthly income and expense rules with idempotent posting when the ledger loads.
- Shopping and wish lists with item completion and removal.
- Date-range income and expense totals, expense categories and daily spending lists.
- On-demand GitHub release checks with ABI-aware selection and browser-based release review.

## Build 5 implementation

- Refined dashboard based on the approved reference, with compact normal-size controls and larger-text reflow.
- In-range monthly spending calendar and daily amounts in the spending report.
- Android home-screen shortcuts for opening MoneyTrack and entering income or expenses. The widget displays no ledger amounts and uses no periodic background updates.

## Build 6 implementation

- Separate debt principal and repayments for borrowed and lent money. The Debts screen shows outstanding amounts and repayment history.
- Linked partial or full expense refunds from history, with an original-amount cap and same-wallet credit.
- Atomic category splits against an explicit expense total. Categorized lines appear in transaction history.
- One-time bills and weekly or monthly bills and subscriptions, with recorded occurrence payments and a configurable Android payment-due reminder.
- Wallet-filtered net spending reports, highest net expense category, and user-selected PDF and Excel file exports on Android.

## Build 7 implementation

- Optional 6–12 digit PIN, Keystore-backed PIN verification, configurable auto-lock and strong biometric unlock on Android 11 or later. Device validation is pending.
- Android encrypted backup and restore for records, wallets, receipts, app appearance and reminder preferences. A separate backup passphrase protects the file.
- Wallet name and type editing while retaining historical balances and links. One compressed receipt photo per expense, with replacement and delete undo.

## Build 8 implementation

- Rename or archive custom categories, including child categories. Archived categories are hidden from new-entry forms while existing transactions and schedules remain usable.
- Track fixed agreed interest separately from principal. Record interest as income from lending or as an expense from borrowing when it is paid.
- Assign parts of an existing expense to named people and apply partial or full reimbursements to a receiving wallet. Refunds and allocated shares cannot exceed the original expense.
- Reverse refunds, principal repayments, interest repayments and shared settlements while retaining the original records.
- View today's, weekly and monthly food totals by wallet, recent goal movements and six-month savings contributions and withdrawals.
- Open the food report from the Android home-screen widget. The shortcuts have English and Sinhala labels and display no financial amounts.
- Verify a user-selected release APK against the GitHub asset digest and match package, signing certificate, ABI and increasing version code before opening Android's installer.
