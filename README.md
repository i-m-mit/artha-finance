# Artha

Artha is a local-first personal finance tracker. Record income and expenses, plan recurring payments, and see where your money goes without connecting a bank account or signing up for a cloud service.

![Artha demo dashboard with monthly balances, cash flow and spending by category](docs/dashboard.png)

## Quick start

You need **Node.js 20+** and the **SQLite CLI** (`sqlite3` with JSON support). There are no npm dependencies or build steps.

From the repository root:

```sh
node --version
sqlite3 --version
node server.mjs
```

Open [http://127.0.0.1:4173](http://127.0.0.1:4173). Explore the sample ledger, then choose **Demo → Switch to personal**. Add an account and its opening balance. Wait for **SQLite · Saved** before closing the app. Stop the server with Ctrl+C.

## What you can track

- **Accounts and cash flow:** Record income, expenses and transfers. Transfers change account balances without counting as spending.
- **Budgets and bills:** Set monthly and yearly category limits, schedule repeating transactions and see in-app reminders.
- **Projects and trips:** Add tags like `#GoaTrip` to group purchases across categories, filter by tag and save the view.
- **Loans and receipts:** Log repayments separately from your accounts and attach a photo to a transaction.
- **Reports:** Compare monthly spending, explore category totals and export filtered transactions as CSV.

Artha uses one currency per ledger. The default is INR. Changing the currency label does not convert existing amounts. Scheduled entries post when the app is open or next reopened; Artha never initiates bank payments.

## Your data

Personal mode stores encrypted snapshots in SQLite on your computer. The browser keeps an **unencrypted** offline copy and queues pending changes. Demo records are separate. Back up the entire private data directory, including the recovery key, outside this repository. JSON exports are also unencrypted.

Artha is designed for a trusted personal computer, not a public server. **Do not expose it directly to the internet.** The iPhone web app can sync over trusted HTTPS using a pairing code. The plain HTTP Wi-Fi preview is for demo data only. GitHub Pages alone cannot run the SQLite server.

[User guide](docs/guide.md) · [Backups and recovery](docs/guide.md#storage-and-backups) · [iPhone setup](docs/guide.md#on-iphone) · [Security notes](SECURITY.md)

## Development

```sh
node --test
```

Tests use synthetic records and temporary databases. The [CI workflow](.github/workflows/ci.yml) checks JavaScript syntax and runs the tests on macOS and Linux.

| Path | Purpose |
| --- | --- |
| [dist/](dist/) | Hand-written HTML, CSS and JavaScript served directly. This is source, not generated output. |
| [server.mjs](server.mjs) | Local HTTP/HTTPS server, static file allowlist and sync endpoints |
| [sqlite.mjs](sqlite.mjs) | SQLite revisions, conflict checks and automatic backups |
| [ledger.test.js](ledger.test.js) · [sqlite.test.mjs](sqlite.test.mjs) | Ledger, recurrence, migration and persistence tests |

See [Contributing](CONTRIBUTING.md) for a safe development setup and pre-commit checks.

## License

Artha is licensed under the [MIT License](LICENSE).
