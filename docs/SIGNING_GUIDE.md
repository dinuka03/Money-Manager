# Android signing

CI builds debug-signed APKs for testing. Debug certificates can differ between runs, so an in-place upgrade between test builds may fail. Preserve any test data before uninstalling a previous debug build.

For production, the owner should create a dedicated release key under their control, back up the keystore and passwords separately in protected storage, and record the public certificate fingerprint. Use an access-controlled GitHub Actions Environment with approved release secrets for builds. Keep the application ID and certificate stable and verify every APK with `apksigner verify --print-certs` before publishing it. Production signing remains pending.

Run the following on the owner’s trusted machine from a private directory outside the repository. Enter passwords interactively when prompted.

```sh
keytool -genkeypair -storetype PKCS12 -keystore moneytrack-release.p12 \
  -alias moneytrack -keyalg RSA -keysize 3072 -validity 10000
keytool -list -v -keystore moneytrack-release.p12 -alias moneytrack
```

Keep encrypted offline recovery copies and verify they can be opened before the first release. Configure the release job to load the keystore into temporary runner storage only after an environment approval. Require successful checks, signature verification against the recorded fingerprint, and an upgrade test before publishing.

The `android-signing` environment already requires repository-owner review and is restricted to `signing-test-*` tags. Restrict creation of matching tags to release maintainers. Enter the credentials directly in the environment under GitHub Settings. Review the exact commit and workflow before approving the environment job.

- Environment secrets `ANDROID_KEYSTORE_BASE64` and `ANDROID_KEYSTORE_PASSWORD` hold the encoded PKCS12 file and its password. Treat the encoded file like the key itself.
- Environment variables `ANDROID_KEY_ALIAS` and `ANDROID_SIGNER_SHA256` hold the key alias and SHA-256 certificate fingerprint from `keytool -list -v`.
- For the upgrade baseline, review and tag Build 7 application commit `0090b59` as `signing-test-7`. Review and tag the verified Build 8 application commit as `signing-test-8`. Use lightweight tags and approve each waiting `android-signing` job only after confirming the source commit and reviewed `.github/workflows/android.yml`. The job checks the pinned certificate, package ID, architecture and expected ABI-specific version code before uploading test APKs.
- Keep two encrypted backups in separate owner-controlled locations and store the recovery instructions and password separately. Periodically verify a backup against the saved fingerprint.

Builds 1 and 2 used different debug keys. A fresh permanent key cannot upgrade either build in place. Preserve existing installations. To verify future upgrades, sign two increasing version codes with the same owner key, install the first on a test phone, enter mock records, then install the second using `adb install -r` and check those records.

## Windows provisioning

In PowerShell, from a private directory outside the repository, run the following with the installed JDK. Use a strong password and enter it at the prompt. Skip the generation command if you already have the dedicated owner PKCS12 file.

```powershell
$moneyTrackKeytool = (Get-Command keytool.exe -ErrorAction Stop).Source
& $moneyTrackKeytool -genkeypair -storetype PKCS12 -keystore moneytrack-release.p12 -alias moneytrack -keyalg RSA -keysize 3072 -validity 10000
& $moneyTrackKeytool -list -v -keystore moneytrack-release.p12 -alias moneytrack
```

Copy the SHA-256 certificate fingerprint to `ANDROID_SIGNER_SHA256` and set `ANDROID_KEY_ALIAS` to the alias you used. Add the keystore password as `ANDROID_KEYSTORE_PASSWORD`. To prepare `ANDROID_KEYSTORE_BASE64` locally without displaying it, disable clipboard history and clipboard sync before copying, paste directly into the environment secret field, then clear the clipboard.

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path -LiteralPath '.\moneytrack-release.p12').Path)) | Set-Clipboard
# After pasting directly into the Android signing environment and saving the secret
Set-Clipboard -Value ' '
```

## Build 8 release sequence

1. Install the owner-signed Build 7 on a test phone or separate test profile. Use the same ABI for the Build 8 upgrade. Enter test wallet, expense, receipt, debt, bill and reminder records. Create an encrypted backup and record the expected totals.
2. Verify both APKs with `apksigner verify --print-certs` and check the ABI and package with `aapt dump badging`. The owner certificate fingerprint must match on both builds. Confirm ARM64 codes 2007 → 2008 or ARM32 codes 1007 → 1008.
3. Install the signed Build 8 using `adb install -r` on the same test installation. Compare records, balances, receipt, reminders and app-lock settings. Complete the device checklist before promoting the reviewed work to `main`. Keep existing installations and data.
4. Once GitHub recognizes the draft workflow from the default branch, run Prepare owner-verified release draft from `develop` with the successful `signing-test-8` workflow run ID, release tag `v1.0.0+8` and the completed device verification checkbox. It checks the signed artifact manifest and produces a draft. Review its commit, APKs, release notes and verification evidence before publishing manually.

The installed JDK on the project PC also has `keytool.exe` next to `java.exe`. If PowerShell cannot resolve it, substitute the full path to that installed executable.

## Build 9

Provision the same four inputs in GitHub Settings under the protected `android-signing` environment. Use the Build 8 verified application commit `5193b2a` for a `signing-test-8` baseline and the verified Build 9 application commit for `signing-test-9`. Review and approve each protected job. Verify the same certificate and ABI across ARM64 2008 to 2009 or ARM32 1008 to 1009 before testing the in-place upgrade.

The optimized installable test APKs have a temporary certificate generated for each CI run. Use a dedicated test device or isolated emulator without another MoneyTrack installation. Changing profiles on the same device does not bypass Android's package signature check. Retain existing installations and data for the owner-signed upgrade test.
