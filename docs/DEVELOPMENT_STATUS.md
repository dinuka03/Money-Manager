# Development status

Development is on `develop`. The Flutter Android scaffold was generated in [bootstrap run 47343701264](https://github.com/dinuka03/Money-Manager/actions/runs/47343701264) and committed as `29f3cca`. The first Android verification run passed dependency resolution and formatting, then failed analysis. Follow-up work resolved the source symbol collision and added SQLite and widget tests.

Run `47345243941` passed formatting and static analysis, then exposed an incompatibility between the SQLite FFI adapter and its transitive SQLite dependency. Run `47345671795` passed all six tests with a compatible SQLite dependency and found the runner lacked `sdkmanager` on its `PATH`. The budget migration milestone adds an explicit SDK setup step. Use the committed lockfile for regular builds.

## Verified Android milestone

[Run 47346927371](https://github.com/dinuka03/Money-Manager/actions/runs/47346927371) succeeded on application commit `d5b8fcc`. It enforced the lockfile, checked Dart formatting, passed Flutter analysis and all seven automated tests, compiled the debug APK and verified its Android signature. The test suite covered integer calculations, SQLite transfer conservation and undo, paginated history, the v1-to-v2 migration and budgets, and the dashboard UI.

[Download the debug APK ZIP](https://github.com/dinuka03/Money-Manager/actions/runs/47346927371/artifacts/15848792185). It is intended for testing with mock data. Physical phone checks, performance measurements, production signing and a stable release are pending.

## Build 2 verification

[Run 47350784529](https://github.com/dinuka03/Money-Manager/actions/runs/47350784529) passed on application commit `9717d5a`. It enforced the lockfile, checked Dart formatting, passed static analysis and all nine Flutter tests, compiled Android build `1.0.0+2`, passed the Android JVM suite with three calendar scheduling cases, verified the APK signature and uploaded the [debug APK ZIP](https://github.com/dinuka03/Money-Manager/actions/runs/47350784529/artifacts/15850371674). The first preparation run surfaced Dart analysis findings that were fixed before the verified run.

The application ID remains `com.dinuka03.moneytrack` and the database remains at schema version 2. A local check confirmed build number 2 and its valid APK Signature Scheme v2 signature. Its Android Debug certificate differs from build 1, which prevents an in-place installation over that APK. No Android device was connected for notification integration tests. Production signing remains pending.

## Continuation

Build 3 refines the dashboard, adds independent savings goals and configurable reminder snooze, and prepares optimized release packaging and protected signing. The first cloud pass surfaced two brace-style findings in the savings write path, corrected in the follow-up. The existing app ID stays in place. Database version 3 adds savings tables. The `android-signing` GitHub environment was configured after owner authorization with the owner as required reviewer and a `signing-test-*` tag policy. The owner-controlled key inputs and an upgrade test with two signed version codes remain pending.

1. Review the latest [Android verification run](https://github.com/dinuka03/Money-Manager/actions/workflows/android.yml), download the debug APK and execute the physical-device cases in [Testing](TESTING.md).
2. Verify the reminder scheduler, meal actions and quick access notification on hardware. Cover reboot, clock and time-zone changes, permission changes, Doze and force-stop. Follow up with Android home-screen widgets and any OEM-specific issues found during testing.
3. Add category management, then model savings reservations, debt principal and refunds explicitly so they preserve net assets and affect reports only where intended. Add upgrade fixtures and accounting tests before adding the corresponding UI.
4. Add localization, backup and restore, app locking, reports and remaining features from the [feature checklist](FEATURES.md).
5. Configure the owner’s signing identity and verify an in-place upgrade before opening a release PR to `main`. Follow the [signing guide](SIGNING_GUIDE.md) and [update guide](UPDATE_GUIDE.md).
