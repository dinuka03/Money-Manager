# Android signing

CI builds debug-signed APKs for testing. Debug certificates can differ between runs, so an in-place upgrade between test builds may fail. Preserve any test data before uninstalling a previous debug build.

For production, the owner should create a dedicated release key under their control, back up the keystore and passwords separately in protected storage, and record the public certificate fingerprint. Use an access-controlled GitHub Actions Environment with approved release secrets for builds. Keep the application ID and certificate stable and verify every APK with `apksigner verify --print-certs` before publishing it. Production signing remains pending.
