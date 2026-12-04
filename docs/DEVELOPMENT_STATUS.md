# Development status

Development is on `develop`. The Flutter Android scaffold was generated in [bootstrap run 47343701264](https://github.com/dinuka03/Money-Manager/actions/runs/47343701264) and committed as `29f3cca`. The first Android verification run passed dependency resolution and formatting, then failed analysis. Follow-up work resolved the source symbol collision and added SQLite and widget tests.

Run `47345243941` passed formatting and static analysis, then exposed an incompatibility between the SQLite FFI adapter and its transitive SQLite dependency. Run `47345671795` passed all six tests with a compatible SQLite dependency and found the runner lacked `sdkmanager` on its `PATH`. The budget migration milestone adds an explicit SDK setup step. Use the committed lockfile for regular builds.

## Verified Android milestone

[Run 47346927371](https://github.com/dinuka03/Money-Manager/actions/runs/47346927371) succeeded on application commit `d5b8fcc`. It enforced the lockfile, checked Dart formatting, passed Flutter analysis and all seven automated tests, compiled the debug APK and verified its Android signature. The test suite covered integer calculations, SQLite transfer conservation and undo, paginated history, the v1-to-v2 migration and budgets, and the dashboard UI.

[Download the debug APK ZIP](https://github.com/dinuka03/Money-Manager/actions/runs/47346927371/artifacts/15848792185). It is intended for testing with mock data. Physical phone checks, performance measurements, production signing and a stable release are pending.

## Continuation

Build 2 is under verification on `develop`. It adds the native reminder scheduler, five default reminders, a reminder settings screen, notification actions, a meal report and an optional quick access notification. The application ID remains `com.dinuka03.moneytrack` and the database remains at schema version 2.

1. Review the latest [Android verification run](https://github.com/dinuka03/Money-Manager/actions/workflows/android.yml), download the debug APK and execute the physical-device cases in [Testing](TESTING.md).
2. Add category management, then model savings reservations, debt principal and refunds explicitly so they preserve net assets and affect reports only where intended. Add upgrade fixtures and accounting tests before adding the corresponding UI.
3. Build the persisted reminder scheduler with stable alarm IDs and permission-aware delivery. Add meal actions, then widgets and quick access notifications. Verify reboot, time changes and force-stop on hardware.
4. Add localization, backup and restore, app locking, reports and remaining features from the [feature checklist](FEATURES.md).
5. Configure the owner’s signing identity and verify an in-place upgrade before opening a release PR to `main`. Follow the [signing guide](SIGNING_GUIDE.md) and [update guide](UPDATE_GUIDE.md).
