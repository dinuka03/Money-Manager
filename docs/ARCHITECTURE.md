# Architecture

The Flutter app starts a Riverpod scope. The ledger provider owns a lazy SQLite connection. The dashboard reads a snapshot through a FutureProvider and invalidates it after writes. SQLite provides local persistence and SharedPreferences stores presentation settings. Core functionality has no account or backend dependency.

Dependencies in the current app include Flutter 3.38.5, Riverpod 2.6.1, sqflite 2.4.2 and SharedPreferences 2.5.3. The lockfile records transitive versions.

Android owns reminder schedules in app-private preferences and uses one-shot `AlarmManager` alarms and a receiver to deliver them. Each reminder has a stable alarm identity and an occurrence timestamp so stale broadcasts cannot post a second alert. Flutter configures reminders and consumes supported notification routes through a platform channel. Notification financial summaries read the existing SQLite data without writing ledger records. No continuous background service is used.

App locking, backup encryption, and database encryption are separate controls. An app lock restricts app access. Backup encryption protects an exported copy using a separate key. Database encryption protects the local database at rest. None of those three controls is currently implemented. Platform app-private storage and Android backup opt-out provide the current storage boundary.
