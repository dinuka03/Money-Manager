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
