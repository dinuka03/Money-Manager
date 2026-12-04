# Verification

The cloud suite includes decimal parsing, display, SQLite transfer conservation, deletion and undo, paginated history, a version 1 to version 2 SQLite migration and budget accounting, and a widget smoke test for an empty ledger and the visibility toggle. Actual results are tracked in [development status](DEVELOPMENT_STATUS.md).

On a physical Android phone, verify installation, the launcher and splash, app restart and record persistence, back-dated entries, transfer editing, delete and undo, theme persistence, navigation at large font sizes, and low-storage behavior. Profile a large ledger and test upgrading over a previous signed build before release. Test notification permissions, reboot, time changes and force-stop when reminders are implemented.
