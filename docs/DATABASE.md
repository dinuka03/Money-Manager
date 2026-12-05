# Database

`moneytrack.db` is a SQLite database using schema version 8. Foreign keys are enabled per connection.

- `wallets` stores wallet ID, case-insensitively unique name, cash or bank type, and opening amount.
- `entries` stores ID, source wallet, optional target wallet, type, integer amount, category, note and occurrence timestamp.
- Entries are indexed by occurrence time and ID, source wallet and target wallet.
- `budgets` stores one limit per calendar period and category. An empty category means all expenses. Parent categories include their subcategories.

An opening balance does not enter income totals. A transfer is one row that debits the source and credits the target. Income and expense reports sum only their respective entry types. All amounts are integer hundredths of a rupee. The dashboard reads its snapshot inside a transaction and limits recent entries to 20.

Schema version 2 creates the budgets table during an upgrade from version 1. It leaves wallet and entry rows intact. The migration test opens a populated version 1 fixture through the current schema and checks the preserved ledger and newly added budget behavior.

Build 2 keeps schema version 2. Meal reports use the three existing Breakfast, Lunch and Dinner expense categories. Reminder schedules and visibility preferences are stored separately in Android app-private preferences. A notification action opens a transaction form, and the ledger changes only when the user saves the form.

Build 3 adds schema version 3. The upgrade creates `savings_goals` and `savings_movements` with a foreign key and goal index, leaving prior tables intact. Savings are planning records independent of wallet transactions. Contributions advance goal progress without counting as income, expenses or another wallet balance. A withdrawal cannot exceed the goal balance, and its check and insert run in one SQLite transaction.

Build 6 upgrades schema version 4 to 5 by adding `refunds`, `debts`, `debt_repayments`, `bills`, `bill_payments` and the `money_activity` view. It preserves existing wallet and transaction IDs. Debt principal and repayments affect cash balances without entering income or expense totals. Refunds reduce net expenses in the refund period, retain the original category, and credit the original wallet. They cannot exceed the remaining original amount. Original expenses and bill payments with links are protected against generic edits and deletion.

Split expenses create all category lines in one SQLite transaction. A bill payment and its next occurrence advance together. The bill and due-date key guards against duplicate payment. Monthly rules retain the original day-of-month anchor, with shorter months clamped to their last day. Android due-date notifications reuse the existing alarm schedule and show only a count of due or overdue payments.

Build 4 creates `custom_categories`, `recurring_rules` and `personal_lists` in schema version 4. Category paths are saved as text in each entry to preserve historical names. Recurring rules store a calendar anchor and a due ordinal. A single transaction posts due entries and advances that ordinal, so retries or concurrent refreshes cannot insert the same occurrence twice. Monthly rules preserve their original day where possible and use the last day in shorter months. A refresh processes at most 120 occurrences per rule. Personal list items do not post transactions.

Build 7 adds `receipts` and `backup_preferences` in the schema 5-to-6 migration. Each receipt is a JPEG BLOB tied to an existing entry and limited to 650,000 bytes. An entry deletion cascades to its receipt. Undo restores the entry and receipt together. Wallet edits preserve the wallet ID and opening amount.

Backup format 1 encrypts a versioned, allowlisted record snapshot with AES-256-GCM and a key derived from the backup passphrase. Device credentials and app lock settings stay on the device. Restore authenticates the file before asking for replacement approval. Schema, foreign keys and linked financial totals are checked inside the transaction that replaces rows. A journal stores settings and reminder preferences until both are reapplied. If applying preferences is interrupted, open Encrypted backup and use Finish restore. The live database remains in Android app-private storage.

Schema 7 adds custom category archive flags, debt interest terms and repayments, shared expense allocations and reimbursements, and reversal markers. The migration retains existing record IDs, wallets and attachments. An active shared allocation reserves part of the original expense against overlapping refunds. Its settlements credit the receiving wallet and reduce net expense in the settlement period. A reversal keeps the source record and excludes its effect from balances and reports. Principal repayments remain outside income and expenses. Paid interest enters income or expenses according to the debt direction. Backup format 2 includes the new tables and the restore path still accepts format 1.

Schema 8 adds entry reversal markers, archived bill payment links, split groups and savings goal metadata. It preserves the existing entries, receipts and wallets. The ledger excludes reversed entries from balances and spending while showing them in history. Bill repayment after reversal retains the old payment link in its audit table. Existing split rows are left without inferred group IDs. Reservations annotate wallet balances as planning information and post no cash movements. Backup format 3 includes the new tables and retains support for formats 1 and 2.
