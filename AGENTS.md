# MoneyTrack development

- Use `develop` for changes and pull requests for promotion to `main`.
- Preserve existing database records and add tested migrations for future schema versions.
- Store LKR values as integer minor units. Transfers must preserve total balance and remain outside income and expenses.
- Use GitHub Actions for Flutter tooling when the local SDK is unavailable.
- Keep personal records, backups, signing files and credentials out of version control.
- Update the development status with actual verification results.
