# Android builds

GitHub Actions generated the official scaffold using Flutter 3.38.5. The Android verification workflow uses Ubuntu 24.04, Temurin Java 17.0.18+8, Android API 36, Build Tools 36.0.0 and NDK 28.2.13676358.

The workflow resolves packages, checks formatting, runs analysis and tests, builds a debug APK and verifies its certificate. Download `MoneyTrack-Android-debug-test` from a successful [Android verification run](https://github.com/dinuka03/Money-Manager/actions/workflows/android.yml). Extract the ZIP and install `app-debug.apk` on a test device.
