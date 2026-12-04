# Software updates

The initial version is `1.0.0+1`. Keep application ID `com.dinuka03.moneytrack` and the owner-controlled signing identity after the first signed release. Use semantic versions and increase the Android version code for every release.

Build 4 checks the latest published GitHub release on demand. Publish stable tags as `v<major>.<minor>.<patch>+<base-code>` with a base code from 1 through 999, increasing it for every release. Attach owner-signed APKs named `MoneyTrack-arm64-v8a.apk` and `MoneyTrack-armeabi-v7a.apk`. The checker preserves the installed split ABI during upgrades and uses the device ABI order when starting from a universal test build. Android package codes use offsets of 2000 for ARM64 and 1000 for ARM32.

The app opens GitHub for release review. Automated download, encrypted backup, and the installation flow remain pending. Before publishing an update, install two builds with the same owner certificate and increasing codes over existing mock data on a physical device. Test the backup workflow before offering in-app installation.
