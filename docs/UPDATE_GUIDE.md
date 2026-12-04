# Software updates

The initial version is `1.0.0+1`. Keep application ID `com.dinuka03.moneytrack` and the owner-controlled signing identity after the first signed release. Use semantic versions and increase the Android version code for every release.

Before publishing an update, test installing it over the previous signed build with existing data. Implement user-controlled backup and a verified migration before rolling out the first schema change. Use the existing GitHub Releases page for future optional update checks and rely on Android's signature validation and user approval for installation. Update checks and backup are pending.
