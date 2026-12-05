# Development status

## Build 10 Phase 03 Final Stability, Signing and Release Preparation

[Android verification run 47555545896](https://github.com/dinuka03/Money-Manager/actions/runs/47555545896) passed on application commit `3101d6a` (target version `1.0.0+10`, schema 9, `com.dinuka03.moneytrack`).

- **Code & CI Fixes**:
  - Synced the saved language preference (`lang`) to Android `Reminders` on app startup and after encrypted backup restore in [main.dart](file:///d:/Project/Money%20Track/lib/main.dart) so Sinhala notifications work immediately across restarts and restores.
  - Upgraded GitHub Actions in [android.yml](file:///d:/Project/Money%20Track/.github/workflows/android.yml) from Node.js 20 actions (`actions/cache@v4`, `actions/upload-artifact@v4`, `actions/download-artifact@v4`) to Node.js 24-compatible versions (`actions/cache@v5`, `actions/upload-artifact@v6`, `actions/download-artifact@v7`), eliminating the Node.js 20 deprecation warnings.
  - Fixed the `sign` job artifact upload in [android.yml](file:///d:/Project/Money%20Track/.github/workflows/android.yml) from `signed/*.apk` to `signed/` so `SHA256SUMS` is included for `draft-release.yml`, and added `wc -c signed/*.apk` logging.
  - Added [phase03_test.dart](file:///d:/Project/Money%20Track/test/phase03_test.dart) covering duplicate transaction detection, isolated legacy split-expense reversal (without heuristic inference), English/Sinhala `AppL10n` strings, and budget 80%/100% thresholds.
- **Owner Physical-Device Testing (14 of 18 passed, 0 failures)**:
  - **Passed (14)**: More page colored icons, Wallets redesign, Bottom navigation colors, Interactive bar chart, Donut chart, Spending calendar, Calculator keypad, Notification Quick Income, Notification Quick Expense, Notification Quick Transfer, Meal reminder Yes/No, Direct notification meal expense entry, Automatic wallet balance updates, PIN and fingerprint security.
  - **Pending physical-device verification (4)**: Duplicate transaction protection, Editable Planner, Transaction Search, Sinhala notifications.

| Artifact | Compressed ZIP bytes | Decimal MB |
| --- | ---: | ---: |
| Installable optimized test APKs (`arm64-v8a` + `armeabi-v7a`) | 18,314,633 | 18.31 |
| Unsigned optimized candidates (`arm64-v8a` + `armeabi-v7a`) | 18,244,577 | 18.24 |
| Universal debug APK | 71,723,593 | 71.72 |
| Phase 01–03 screen renders (32 PNGs) | 3,357,247 | 3.36 |
| ARM64 size analysis | 823,140 | 0.82 |

[Installable optimized APKs](https://github.com/dinuka03/Money-Manager/actions/runs/47555545896/artifacts/15947448914) · [Unsigned candidates](https://github.com/dinuka03/Money-Manager/actions/runs/47555545896/artifacts/15948051374) · [Universal debug](https://github.com/dinuka03/Money-Manager/actions/runs/47555545896/artifacts/15947841503) · [Screen renders](https://github.com/dinuka03/Money-Manager/actions/runs/47555545896/artifacts/15946973791) · [ARM64 size analysis](https://github.com/dinuka03/Money-Manager/actions/runs/47555545896/artifacts/15947956750)

`origin/main` remains unchanged at `14f8085`. Permanent owner signing (`android-signing` environment provisioning), physical-device verification of the remaining 4 checks, and same-certificate upgrade testing remain pending owner action.

## Build 10 Phase 02 Smart Notifications and Feature Improvements

Build `1.0.0+10` advances the database to schema 9 (`planner_tasks`, `expense_templates`, and `notification_entries` for atomic notification idempotency) with full backward-compatible restore support for Build 7/8/9 backups.

- **Smart Meal Notifications**: Breakfast (09:00), Lunch (13:00), and Dinner (19:00) ask *Yes / No / Snooze* (5, 10, 15, or 30 minutes). Tapping *Yes* when unlocked updates the notification with Android `RemoteInput` (`FLAG_MUTABLE`) to enter the cost directly (supporting `0` for free meals), saves atomically via `NotificationLedger` into `moneytrack.db` without opening the dashboard, refreshes quick balances, and shows a post-save confirmation with *Undo*. *No* records a skipped meal with zero expense.
- **Quick Access Notification & QuickEntryActivity**: Supports *Quick Income*, *Quick Expense* (`RemoteInput` when unlocked), and *Quick Transfer*, optional balance visibility, and a compact dialog-themed `QuickEntryActivity` with wallet, category, amount, and note controls.
- **Notification Security**: When PIN/biometric protection is enabled (`protectionEnabled`), background `RemoteInput` entry and `QuickEntryActivity` are disabled and actions route through `MainActivity` so `AppProtection` / `ProtectionGate` is never bypassed.
- **Feature Improvements**: Added editable daily planner tasks (`PlannerPage`), quick expense templates (`TemplatesPage`), expanded transaction search (by category, note, wallet name, amount, and date), enhanced savings goal cards (percentage, remaining amount, days left, and daily pace), configurable default meal wallet, optional encrypted backup reminder, and English/Sinhala notification localization.

[Android verification run 47551539530](https://github.com/dinuka03/Money-Manager/actions/runs/47551539530) passed on commit `326e9c7`. It passed lockfile enforcement, Dart formatting, Flutter static analysis, all Flutter tests (including `test/phase02_test.dart`, schema migrations, and all 8-screen Phase 01 renders), `flutter build apk --debug`, all Android JVM tests (including 4 new `ReminderScheduleTest` tests for amount parsing, meal categories, occurrence keys, and lock gating), debug signature verification, packaged launcher resource checks, both optimized per-ABI release builds, ephemeral test-key signing, and ARM64 size analysis.

| Artifact | Compressed ZIP bytes | Decimal MB |
| --- | ---: | ---: |
| Installable optimized test APKs (`arm64-v8a` + `armeabi-v7a`) | 18,313,378 | 18.31 |
| Unsigned optimized candidates (`arm64-v8a` + `armeabi-v7a`) | 18,243,537 | 18.24 |
| Universal debug APK | 71,723,144 | 71.72 |
| Phase 01/02 screen renders (32 PNGs) | 3,357,247 | 3.36 |
| ARM64 size analysis | 823,102 | 0.82 |

[Installable optimized APKs](https://github.com/dinuka03/Money-Manager/actions/runs/47551539530/artifacts/15946201650) · [Unsigned candidates](https://github.com/dinuka03/Money-Manager/actions/runs/47551539530/artifacts/15946505643) · [Universal debug](https://github.com/dinuka03/Money-Manager/actions/runs/47551539530/artifacts/15946640051) · [Screen renders](https://github.com/dinuka03/Money-Manager/actions/runs/47551539530/artifacts/15945917197) · [ARM64 size analysis](https://github.com/dinuka03/Money-Manager/actions/runs/47551539530/artifacts/15946351093)

`origin/main` remains unchanged at `14f8085` (PR #1 merging Build 8 `411be2e`). Physical-device verification, permanent owner signing, and Phase 03 remain pending.

## Build 10 Phase 01 UI

Build `1.0.0+10` refreshes the navigation, Wallets, More, Reports, Add Transaction and Settings without a schema migration. Reports use the shared ledger accounting view for daily income and net spending. Calendar and category drill-downs show the latest 100 matching activity lines. The transaction calculator accepts one arithmetic operation per expression and rounds to minor units. Android expense receipts can be attached before saving.

Only the written Phase 01 brief was available in the attachment directory. The new screens follow that brief and the existing approved Home and launcher branding. Wallet creation still accepts the existing Cash and Bank types in schema 8. The UI defines Card and Savings icon treatments, and support for creating those wallet types requires a separate data-model change.

[Android verification run 47546358951](https://github.com/dinuka03/Money-Manager/actions/runs/47546358951) passed on commit `3db4287`. It passed dependency lockfile enforcement, Dart formatting, Flutter static analysis, all Flutter tests (including the 8-screen Light/Deep Dark normal/large renders), `flutter build apk --debug`, the Android JVM reminder/unit tests, debug APK signature verification, packaged launcher resource checks, both optimized per-ABI release builds, ephemeral test-key signing, and ARM64 size analysis. The Wallets total balance card uses `FittedBox` so the balance no longer wraps mid-number at 1.6× text on 320 px widths, and `.github/workflows/android.yml` now caches Gradle to avoid Maven Central HTTP 429 throttling.

| Artifact | Compressed ZIP bytes | Decimal MB |
| --- | ---: | ---: |
| Installable optimized test APKs (`arm64-v8a` + `armeabi-v7a`) | 18,254,014 | 18.25 |
| Unsigned optimized candidates (`arm64-v8a` + `armeabi-v7a`) | 18,183,711 | 18.18 |
| Universal debug APK | 71,676,583 | 71.68 |
| Phase 01 screen renders (32 PNGs) | 3,352,816 | 3.35 |
| ARM64 size analysis | 819,456 | 0.82 |

[Installable optimized APKs](https://github.com/dinuka03/Money-Manager/actions/runs/47546358951/artifacts/15943463704) · [Unsigned candidates](https://github.com/dinuka03/Money-Manager/actions/runs/47546358951/artifacts/15943503499) · [Universal debug](https://github.com/dinuka03/Money-Manager/actions/runs/47546358951/artifacts/15943771523) · [Screen renders](https://github.com/dinuka03/Money-Manager/actions/runs/47546358951/artifacts/15944230135) · [ARM64 size analysis](https://github.com/dinuka03/Money-Manager/actions/runs/47546358951/artifacts/15943982207)

The installable optimized test APKs are signed with an ephemeral run-specific test certificate (not the permanent owner release key). `main` remains unchanged. Physical-device testing, permanent owner signing, and Phase 02 remain pending.

## Build 9 continuation

Build `1.0.0+9` continues the existing localization and financial work on `develop`. Schema 8 adds bill-payment audit history, split groups and reversals, dated savings goals and optional wallet reservations. The daily planner lists bills and savings dates, Budgets compares monthly spending and tracks no-spend days, and Android provides opt-in private budget alerts.

[Android verification run 47483697449](https://github.com/dinuka03/Money-Manager/actions/runs/47483697449) passed on application commit `47b5c6b`. It passed dependency lockfile enforcement, formatting, static analysis, 41 Flutter tests, all nine Android JVM tests, debug and optimized test APK signature checks, the packaged launcher resource check and ARM64 size analysis. The Flutter tests include the older schema migration fixtures, reversal and replacement history, atomic split reversal, wallet reservations, budget arithmetic, and locale key preservation.

| APK | Version code | Bytes | Decimal MB |
| --- | ---: | ---: | ---: |
| Installable ARM64 test | 2009 | 9,496,387 | 9.50 |
| Installable ARM32 test | 1009 | 9,119,561 | 9.12 |
| Unsigned ARM64 candidate | 2009 | 9,454,848 | 9.45 |
| Unsigned ARM32 candidate | 1009 | 9,077,438 | 9.08 |

The two installable APKs use the same run-specific test certificate with SHA-256 `457310ca7ca83b8da6c5fbf982528c89e694348b53bb2940573f74c9745097a5`. They target package `com.dinuka03.moneytrack` and are suitable for a clean device or emulator. The test certificate differs from both the universal debug certificate and older builds. Android will reject attempts to replace installations signed with other certificates. The original icon source stayed byte-identical. Both large-text dashboard renders match Build 8 exactly. The normal-text renders differ only in the chart weekday initials, which use the current date.

[Installable optimized APKs](https://github.com/dinuka03/Money-Manager/actions/runs/47483697449/artifacts/15917018901) · [Unsigned candidates](https://github.com/dinuka03/Money-Manager/actions/runs/47483697449/artifacts/15917018888) · [Universal debug](https://github.com/dinuka03/Money-Manager/actions/runs/47483697449/artifacts/15917452657) · [Dashboard renders](https://github.com/dinuka03/Money-Manager/actions/runs/47483697449/artifacts/15917800099) · [ARM64 size analysis](https://github.com/dinuka03/Money-Manager/actions/runs/47483697449/artifacts/15917433741)

ADB found no connected device. Complete the owner provisioning in [SIGNING_GUIDE.md](SIGNING_GUIDE.md), sign Build 8 commit `5193b2a` and Build 9 commit `47b5c6b` with the same permanent identity, and complete the [physical-device checklist](TESTING.md) before promotion. No production release was published.

Remaining feature work includes localization of the remaining security, backup, finance, reporting and export strings and Android reminder messages, editable planner tasks, and whole-group reversals for historical splits only when a reliable group identifier exists. Budget alerts are evaluated on ledger refresh while the app is in use. Wallet reservations are planning annotations.

## Build 8 financial features and release preparation

Version `1.0.0+8` advances the database to schema 7. Build 8 adds custom category rename and archive, fixed debt interest, shared-person settlements, selective record reversals, food and savings reports, a Food widget shortcut and verification of a user-selected update APK. The installer handoff requires the GitHub asset digest, an exact package, the installed signer, the expected ABI, a higher code and Android's installation approval.

[Android verification run 47379713715](https://github.com/dinuka03/Money-Manager/actions/runs/47379713715) passed on application commit `5193b2a`. It passed lockfile enforcement, formatting, static analysis, 37 Flutter tests, the nine-test Android JVM suite, debug signature verification, packaged icon checks, both optimized builds and ARM64 size analysis. New tests cover interest and reversal arithmetic, settlement/refund caps, category rename and archive, older backup compatibility, backup-size limits and update metadata checks. Existing safety and rollback tests also passed.

| APK | Version code | Bytes | Decimal MB |
| --- | ---: | ---: | ---: |
| Universal debug | 8 | 146,510,242 | 146.51 |
| Optimized ARM64 | 2008 | 9,105,312 | 9.11 |
| Optimized ARM32 | 1008 | 8,640,530 | 8.64 |

Downloaded APKs matched their GitHub artifact checksums. The package ID is `com.dinuka03.moneytrack` for all three. Each packaged adaptive icon matches the approved visible pixels and retains its round and splash resources. All four Light and Deep Dark dashboard renders at normal and large text sizes match Build 7 byte for byte. Compared with Build 7, ARM64 grew by 27,852 bytes and ARM32 by 31,268 bytes. The debug certificate SHA-256 is `872890e414c90135a2ca9ba4fb4da8a8855fc1a8715a54f0c47b809f44ca80a9`. It differs from the Build 7 debug certificate. Both optimized APKs are unsigned. The four owner-signing inputs are unprovisioned.

[Debug APK ZIP](https://github.com/dinuka03/Money-Manager/actions/runs/47379713715/artifacts/15863304573) · [Optimized unsigned APKs ZIP](https://github.com/dinuka03/Money-Manager/actions/runs/47379713715/artifacts/15863232856) · [Dashboard renders ZIP](https://github.com/dinuka03/Money-Manager/actions/runs/47379713715/artifacts/15862993920) · [ARM64 size analysis](https://github.com/dinuka03/Money-Manager/actions/runs/47379713715/artifacts/15862703984)

ADB detected no device. PIN and biometric behavior, actual Android picker and installer handoff, reminder and receipt restoration on Android, installed size and in-place owner-signed upgrade remain physical-device checks. The release draft workflow received a shell syntax check. No signing or draft release job ran.

### Remaining Build 8 work

1. Owner provisioning and physical upgrade verification. Follow [SIGNING_GUIDE.md](SIGNING_GUIDE.md) to provision the protected environment, sign Builds 7 and 8 using the same certificate, and complete the [physical-device checklist](TESTING.md). The draft release workflow requires confirmation that the checklist passed.
2. Complete screen and notification localization in English and Sinhala and verify typography and line wrapping with a fluent reviewer. The widget labels have both languages.
3. Expand corrections to bill payments and historical category splits where recoverable. Historical category splits have no stored group ID, so avoid inferring links from similar amounts, notes or timestamps. Support built-in category management only after defining how protected meal and budget keys are preserved.
4. Define and implement the remaining planning, savings, budget notification and widget requirements listed in [FEATURES.md](FEATURES.md). The debt interest field is a fixed agreed total, with no automatic rate accrual.

## Build 7 security and backup

Build `1.0.0+7` adds app lock with a salted PIN verifier protected by Android Keystore, retry delays, auto-lock and Android 11+ strong biometric unlock. Protected notifications hide financial amounts. Schema version 6 adds receipt photos and a restore settings journal without rewriting existing financial rows. The backup format authenticates and encrypts the ledger, receipts, app appearance settings and reminder configurations. Restore requires user approval and checks the database before committing replacement rows. PIN and biometric settings stay on the device. Wallet name and type edits preserve balances and transaction references.

[Android verification run 47374762709](https://github.com/dinuka03/Money-Manager/actions/runs/47374762709) passed on application commit `0090b59`. GitHub Actions enforced the package lockfile and Dart formatting, ran Flutter analysis, passed 32 Flutter tests and the seven-test Android JVM suite, verified the debug signature and launcher resources, built both optimized APKs and ran ARM64 size analysis. The Flutter tests include schema 5-to-6 migration, backup round-trip, invalid restore rollback, receipt undo, wallet editing and input validation. The JVM tests cover backup corruption and passphrase rejection and PIN retry delay.

| APK | Version code | Bytes | Decimal MB |
| --- | ---: | ---: | ---: |
| Universal debug | 7 | 146,478,735 | 146.48 |
| Optimized ARM64 | 2007 | 9,077,460 | 9.08 |
| Optimized ARM32 | 1007 | 8,609,262 | 8.61 |

Downloaded artifacts matched GitHub’s checksums. All APKs identify as `com.dinuka03.moneytrack` and match the approved adaptive icon’s visible pixels. The four Light and Deep Dark renders at normal and large text sizes are byte-identical to Build 6. The optimized APKs are unsigned. The debug APK passed APK Signature Scheme v2 verification with certificate SHA-256 `c9e46d6378e0b051162470d06f9e5e55272df7d84266876690121faed712c0bf`. Its certificate differs from Build 6, so Android will reject an in-place update over Build 6’s debug APK. ADB showed no connected device. The protected signing environment still needs all four owner signing inputs.

[Debug APK ZIP](https://github.com/dinuka03/Money-Manager/actions/runs/47374762709/artifacts/15859809176) · [Optimized unsigned APKs](https://github.com/dinuka03/Money-Manager/actions/runs/47374762709/artifacts/15860703467) · [Light and Deep Dark renders](https://github.com/dinuka03/Money-Manager/actions/runs/47374762709/artifacts/15861955427) · [ARM64 size analysis](https://github.com/dinuka03/Money-Manager/actions/runs/47374762709/artifacts/15860877455)

The backup limit is 24 MiB of serialized data, including encoded receipts. Physical-device lock, picker and restore behavior, upgrade behavior, startup, RAM and battery consumption remain unmeasured.

### Remaining Build 7 work

1. Run the phone checks in [TESTING.md](TESTING.md), including biometrics, lock timing, reminder privacy, photo selection, wrong-passphrase and corrupted-file handling, and interrupted restore recovery. Verify a populated Build 6 installation with a same-certificate upgrade once owner signing is ready. Keep existing test installations and their records.
2. Add category rename and archive with stable historical references. Define separate debt principal and interest amounts, model shared-person settlements independently of spending, and reverse linked transactions and their accounting effects atomically. Extend the food and savings reports and test their totals against the ledger.
3. Add complete English and Sinhala strings, test both languages at large text sizes in both themes, and finish the widget requirements beyond the current shortcuts.
4. Implement update integrity and signing checks before opening Android’s installer. Test package, SHA-256, certificate, ABI and increasing version code checks and confirm installation preserves records. Use the owner-controlled signing environment from [SIGNING_GUIDE.md](SIGNING_GUIDE.md).

Development is on `develop`. The Flutter Android scaffold was generated in [bootstrap run 47343701264](https://github.com/dinuka03/Money-Manager/actions/runs/47343701264) and committed as `29f3cca`. The first Android verification run passed dependency resolution and formatting, then failed analysis. Follow-up work resolved the source symbol collision and added SQLite and widget tests.

Run `47345243941` passed formatting and static analysis, then exposed an incompatibility between the SQLite FFI adapter and its transitive SQLite dependency. Run `47345671795` passed all six tests with a compatible SQLite dependency and found the runner lacked `sdkmanager` on its `PATH`. The budget migration milestone adds an explicit SDK setup step. Use the committed lockfile for regular builds.

## Verified Android milestone

[Run 47346927371](https://github.com/dinuka03/Money-Manager/actions/runs/47346927371) succeeded on application commit `d5b8fcc`. It enforced the lockfile, checked Dart formatting, passed Flutter analysis and all seven automated tests, compiled the debug APK and verified its Android signature. The test suite covered integer calculations, SQLite transfer conservation and undo, paginated history, the v1-to-v2 migration and budgets, and the dashboard UI.

[Download the debug APK ZIP](https://github.com/dinuka03/Money-Manager/actions/runs/47346927371/artifacts/15848792185). It is intended for testing with mock data. Physical phone checks, performance measurements, production signing and a stable release are pending.

## Build 2 verification

[Run 47350784529](https://github.com/dinuka03/Money-Manager/actions/runs/47350784529) passed on application commit `9717d5a`. It enforced the lockfile, checked Dart formatting, passed static analysis and all nine Flutter tests, compiled Android build `1.0.0+2`, passed the Android JVM suite with three calendar scheduling cases, verified the APK signature and uploaded the [debug APK ZIP](https://github.com/dinuka03/Money-Manager/actions/runs/47350784529/artifacts/15850371674). The first preparation run surfaced Dart analysis findings that were fixed before the verified run.

The application ID remains `com.dinuka03.moneytrack` and the database remains at schema version 2. A local check confirmed build number 2 and its valid APK Signature Scheme v2 signature. Its Android Debug certificate differs from build 1, which prevents an in-place installation over that APK. No Android device was connected for notification integration tests. Production signing remains pending.

## Build 3 verification

Build 3 refines the dashboard, adds independent savings goals and configurable reminder snooze, and prepares optimized release packaging and protected signing. The first cloud pass surfaced two brace-style findings in the savings write path, corrected in the follow-up. The existing app ID stays in place. Database version 3 adds savings tables. The `android-signing` GitHub environment was configured after owner authorization with the owner as required reviewer and a `signing-test-*` tag policy. The owner-controlled key inputs and an upgrade test with two signed version codes remain pending.

[Build 3 compression run](https://github.com/dinuka03/Money-Manager/actions/runs/47354970430) verified source commit `d08916d`. The lockfile, Dart formatting, analysis, 13 Flutter tests, 4 native scheduler tests, debug APK build and signature checks, both release candidate builds and ARM64 size analysis passed. The local debug APK check confirmed version `1.0.0+3`, application ID `com.dinuka03.moneytrack` and debug certificate SHA-256 `9aa412f336cdf9bc64167bda392cba22e47d5985baa67d37b86644297adbeb65`. The release candidates are unsigned. Their APK version codes are 2003 for ARM64 and 1003 for ARM32.

| APK | Raw file bytes | Decimal MB |
| --- | ---: | ---: |
| Build 2 universal debug | 145,972,884 | 145.97 |
| Build 3 universal debug | 145,984,304 | 145.98 |
| Build 3 ARM64 release before compression | 17,939,016 | 17.94 |
| Build 3 ARM64 release with compression | 8,538,340 | 8.54 |
| Build 3 ARM32 release before compression | 15,517,302 | 15.52 |
| Build 3 ARM32 release with compression | 8,041,102 | 8.04 |

[Debug APK ZIP](https://github.com/dinuka03/Money-Manager/actions/runs/47354970430/artifacts/15852686352) · [Unsigned optimized APKs](https://github.com/dinuka03/Money-Manager/actions/runs/47354970430/artifacts/15851492077) · [Flutter ARM64 analysis](https://github.com/dinuka03/Money-Manager/actions/runs/47354970430/artifacts/15852936452)

Native-library compression cuts the ARM64 APK download by 52.4% compared with the uncompressed ARM64 release candidate. Android extracts the libraries on installation. Installed size, startup time, RAM and battery behavior remain unmeasured because no device was connected.

## Build 4 verification

Build 4 adds schema version 4, categories, recurring transactions, shopping and wish lists, spending reports, and release checks. The first preparation run identified Dart lint findings, corrected with the committed cloud formatting. A follow-up run caught a duplicate insert in the migration test fixture. Run [47359254026](https://github.com/dinuka03/Money-Manager/actions/runs/47359254026) passed formatting, analysis, all 17 Flutter tests, all four Android reminder tests, APK signing verification for the debug artifact, both optimized builds and Flutter size analysis on app commit `00434e6`.

The APKs were downloaded and checked against the artifact digest. `apksigner` verified debug build code 4 and certificate SHA-256 `8c81ed07d8f030a64f9913610dea75699cdea99cec446b57fbcdd2ba1220cc28`. All three APKs identify as `com.dinuka03.moneytrack`. The ARM64 and ARM32 release candidates remain unsigned.

| APK | Version code | Bytes | Decimal MB |
| --- | ---: | ---: | ---: |
| Universal debug | 4 | 146,013,556 | 146.01 |
| Optimized ARM64 | 2004 | 8,698,640 | 8.70 |
| Optimized ARM32 | 1004 | 8,221,026 | 8.22 |

ARM64 grew by 160,300 bytes relative to build 3, with 159,423 bytes of growth in the compressed Dart library. ARM32 grew by 179,924 bytes. These measurements are APK files. No connected device was available to measure installed size or test installation and upgrades.

[Debug APK ZIP](https://github.com/dinuka03/Money-Manager/actions/runs/47359254026/artifacts/15854390468) · [Unsigned candidates](https://github.com/dinuka03/Money-Manager/actions/runs/47359254026/artifacts/15853952597) · [ARM64 analysis](https://github.com/dinuka03/Money-Manager/actions/runs/47359254026/artifacts/15855650000)

## Build 5 implementation

The approved dashboard reference and owner-supplied PNG define the Build 5 visual changes. The full-resolution source is stored byte-for-byte at `assets/branding/app_icon.png`. Only its resized Android launcher and splash derivatives contribute to APK size. The database remains at schema version 4.

[Run 47364687086](https://github.com/dinuka03/Money-Manager/actions/runs/47364687086) passed lockfile enforcement, formatting, static analysis, all 22 Flutter tests, four native scheduler tests, debug signature verification, packaged launcher checks and both optimized builds. It verified commit `6c3c927`. The four Flutter desktop-rendered screenshots show Light and Deep Dark with Material icons at normal 390-logical-pixel width and at 320 logical pixels with 1.6× text. Larger text stacks the monthly totals and wraps the action tiles. These renders do not include Android system UI.

The original source SHA-256 is `b6bdf1b2c769963290dcadb4580ee08b50b137dbb2480f420338926609808026`. An independent check verified that the visible pixels of the 324×324 adaptive foreground in the debug APK match the generated derivative. Both optimized APKs retain the approved adaptive foreground, legacy and round icon references, splash and widget resources. The debug APK was independently signature-verified. Its Android Debug certificate differs from Build 4. The optimized release candidates are unsigned and neither permanent signing nor physical-device installation has been tested.

| APK | Version code | Bytes | Decimal MB |
| --- | ---: | ---: | ---: |
| Universal debug | 5 | 146,377,091 | 146.38 |
| Optimized ARM64 | 2005 | 8,961,092 | 8.96 |
| Optimized ARM32 | 1005 | 8,483,754 | 8.48 |

ARM64 is 262,452 bytes larger than Build 4, with only 8,224 bytes of increase in the compressed Dart library. The launcher and splash artwork account for most of the added APK size. Installed footprint and runtime performance were not measured.

[Dashboard renders](https://github.com/dinuka03/Money-Manager/actions/runs/47364687086/artifacts/15854859416) · [Debug APK ZIP](https://github.com/dinuka03/Money-Manager/actions/runs/47364687086/artifacts/15854824581) · [Unsigned candidates](https://github.com/dinuka03/Money-Manager/actions/runs/47364687086/artifacts/15857345253) · [ARM64 size analysis](https://github.com/dinuka03/Money-Manager/actions/runs/47364687086/artifacts/15855994388)

## Build 6 implementation

Build 6 adds the v5 finance tables and accounting view, debts and repayments, linked refunds, atomic category splits, and one-time and recurring bills. Bills use explicit payment recording and the existing Android alarm scheduler for due-date reminders. Spending reports use the shared accounting view and support wallet filters, local insights and PDF or XLSX export through the Android document picker. The first cloud preparation run identified a refund amount type error and lint findings, corrected in the formatted source.

[Run 47369441925](https://github.com/dinuka03/Money-Manager/actions/runs/47369441925) verified app commit `9148b23`. Formatting, static analysis, 27 Flutter tests, five Android JVM tests, launcher resource verification, debug signing and both optimized APK builds passed. The five JVM cases include four reminder scheduler tests and one workbook encoding test. Four Build 6 dashboard PNGs matched the Build 5 PNGs byte-for-byte.

The APKs were downloaded and checked against their artifact digests. All identify as `com.dinuka03.moneytrack`. The debug certificate SHA-256 is `7f89f7eeee9aaeaaad2dc011e3a547d4d0f854c5a2b1f0ac4fd68bf607970e5d`. The optimized release APKs remain unsigned.

| APK | Version code | Bytes | Decimal MB |
| --- | ---: | ---: | ---: |
| Universal debug | 6 | 146,429,263 | 146.43 |
| Optimized ARM64 | 2006 | 9,009,336 | 9.01 |
| Optimized ARM32 | 1006 | 8,539,358 | 8.54 |

ARM64 grew 48,244 bytes and ARM32 grew 55,604 bytes compared with Build 5. Installed size was not measured. ADB found no connected device, so live reminders, file picker and PDF opening, installation and upgrade checks remain pending.

[Debug APK ZIP](https://github.com/dinuka03/Money-Manager/actions/runs/47369441925/artifacts/15859109310) · [Optimized unsigned APKs](https://github.com/dinuka03/Money-Manager/actions/runs/47369441925/artifacts/15859671054)

## Continuation

Use the [remaining Build 7 work](#remaining-build-7-work) list and the [feature checklist](FEATURES.md) for implementation. Physical-device verification should still cover due-date notifications, meal actions, quick access, reminder reboot and time-zone reconciliation, exact alarm permissions, and opening PDF and Excel exports.

The protected signing environment uses owner approval and signing-test tags. Follow the [signing guide](SIGNING_GUIDE.md) for owner provisioning, workflow review and testing two increasing version codes signed with the same certificate. Verify package, ABI and certificate on both artifacts before testing installation. Review the [update guide](UPDATE_GUIDE.md) before opening a production release PR to `main`.
