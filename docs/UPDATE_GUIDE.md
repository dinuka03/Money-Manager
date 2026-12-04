# Software updates

The initial version is `1.0.0+1`. Keep application ID `com.dinuka03.moneytrack` and the owner-controlled signing identity after the first signed release. Use semantic versions and increase the Android version code for every release.

Build 4 checks the latest published GitHub release on demand. Publish stable tags as `v<major>.<minor>.<patch>+<base-code>` with a base code from 1 through 999, increasing it for every release. Attach owner-signed APKs named `MoneyTrack-arm64-v8a.apk` and `MoneyTrack-armeabi-v7a.apk`. The checker preserves the installed split ABI during upgrades and uses the device ABI order when starting from a universal test build. Android package codes use offsets of 2000 for ARM64 and 1000 for ARM32.

Open GitHub from the app to review and download the matching APK. When GitHub supplies a SHA-256 asset digest, use Verify downloaded APK to pick the file. MoneyTrack checks the digest, package name, installed signing certificate, expected ABI and strictly higher version code before offering to open Android's installer. Android separately asks for installation permission and final confirmation. The flow accepts files up to 20 MiB. An APK signed with a different key fails verification, including a release APK selected inside a debug installation.

Before publishing, complete the [physical-device checklist](TESTING.md) and the [same-certificate signing and upgrade instructions](SIGNING_GUIDE.md). The release workflow prepares a draft from owner-signed artifacts and verifies the package, architecture, version and signing certificate across both APKs. The owner reviews device evidence and publishes separately.
