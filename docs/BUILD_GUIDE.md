# Android builds

GitHub Actions generated the official scaffold using Flutter 3.38.5. The Android verification workflow uses Ubuntu 24.04, Temurin Java 17.0.18+8, Android API 36, Build Tools 36.0.0 and NDK 28.2.13676358.

The workflow resolves packages, checks formatting, runs analysis and tests, builds a debug APK and verifies its certificate. Download `MoneyTrack-Android-debug-test` from a successful [Android verification run](https://github.com/dinuka03/Money-Manager/actions/workflows/android.yml). Extract the ZIP and install `app-debug.apk` on a test device.

Build `1.0.0+2` adds Android JVM tests for reminder calendar scheduling. Its debug signing certificate differs from build 1, so Android rejects an in-place upgrade. Use a separate test device to preserve the existing installation and its data.

Build 3 produces separate optimized ARM64 and ARM32 release candidates. Cloud packaging enables native library compression for those downloads, with R8, resource shrinking and Flutter tree shaking enabled. Android extracts compressed libraries at installation. Use the workflow size report for download sizes and device storage settings to measure installed footprint separately. Flutter applies per-ABI version-code offsets, so compare upgrades using the same ABI and an increasing base build number.

With no local Flutter SDK, a development commit containing `[prepare]` runs dependency resolution and formatting in the cloud and uploads `resolved-sources`. Check its source commit and archive digest before applying the files to a clean checkout of that commit. Commit the result to `develop`. CI enforces the checked-in lockfile and formatting on regular commits and pull requests.
