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

After owner authorization, create the `android-signing` environment with required reviewers and a deployment tag filter for `signing-test-*`. Restrict creation of matching tags to release maintainers. Review the exact commit and workflow before approving the environment job. Enter the credentials directly in GitHub Settings.

- Environment secrets `ANDROID_KEYSTORE_BASE64` and `ANDROID_KEYSTORE_PASSWORD` hold the encoded PKCS12 file and its password. Treat the encoded file like the key itself.
- Environment variables `ANDROID_KEY_ALIAS` and `ANDROID_SIGNER_SHA256` hold the key alias and SHA-256 certificate fingerprint from `keytool -list -v`.
- Tag the reviewed commit with a `signing-test-*` tag after these protections are configured. The job signs artifacts from its own verified run, checks the pinned certificate, and uploads test APKs without creating a release.
- Keep two encrypted backups in separate owner-controlled locations and store the recovery instructions and password separately. Periodically verify a backup against the saved fingerprint.

Builds 1 and 2 used different debug keys. A fresh permanent key cannot upgrade either build in place. Preserve existing installations. To verify future upgrades, sign two increasing version codes with the same owner key, install the first on a test phone, enter mock records, then install the second using `adb install -r` and check those records.
