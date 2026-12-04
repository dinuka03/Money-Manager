# Database

`moneytrack.db` is a SQLite database using schema version 1. Foreign keys are enabled per connection.

- `wallets` stores wallet ID, case-insensitively unique name, cash or bank type, and opening amount.
- `entries` stores ID, source wallet, optional target wallet, type, integer amount, category, note and occurrence timestamp.
- Entries are indexed by occurrence time and ID, source wallet and target wallet.

An opening balance does not enter income totals. A transfer is one row that debits the source and credits the target. Income and expense reports sum only their respective entry types. All amounts are integer hundredths of a rupee. The dashboard reads its snapshot inside a transaction and limits recent entries to 20.

Version 1 has no earlier schema to upgrade. Add incremental migrations and test them against a preserved older database fixture before shipping the next schema version.
