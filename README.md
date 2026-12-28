<p align="center">
  <img src="dist/icon.png" width="76" alt="">
</p>

<h1 align="center">Artha</h1>

<p align="center">
  <strong>Local-first personal finance for the web and iPhone.</strong><br>
  Track spending, plan bills and see what you have left each month.<br>
  No bank connection or cloud account required.
</p>

<p align="center">
  <a href="https://github.com/i-m-mit/artha-finance/actions/workflows/ci.yml"><img src="https://github.com/i-m-mit/artha-finance/actions/workflows/ci.yml/badge.svg" alt="CI status"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-5040CF" alt="MIT license"></a>
  <a href="#run-the-web-app"><img src="https://img.shields.io/badge/Node.js-20%2B-007557" alt="Node.js 20 or later"></a>
  <a href="#run-the-iphone-app"><img src="https://img.shields.io/badge/iOS-17%2B-1263BA" alt="iOS 17 or later"></a>
</p>

<p align="center">
  <a href="#quick-start">Quick start</a> ·
  <a href="#what-you-can-do">Features</a> ·
  <a href="docs/guide.md">User guide</a> ·
  <a href="#privacy-and-backups">Privacy</a> ·
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

![Artha web dashboard showing a demo month's balances, six months of cash flow and spending by category](docs/dashboard.png)

[Web dashboard in dark mode](docs/dashboard-dark.png) · [Budgets in a mobile browser](docs/web-budgets.png)

## Artha on iPhone

<p align="center">
  <img src="docs/iphone-light.png" width="24%" alt="Overview with balances and a grocery budget alert">
  <img src="docs/iphone-activity.png" width="24%" alt="Activity with color-coded categories and a friends hashtag">
  <img src="docs/iphone-budgets.png" width="24%" alt="Monthly budget with remaining balance and category limits">
  <img src="docs/iphone-dark.png" width="24%" alt="Overview in dark mode">
</p>

The native SwiftUI app works offline on its own. Start with a blank ledger, explore a year of sample transactions or bring over a web backup. If you want both devices to stay in sync, you can pair the app with a Mac on your network.

## What you can do

| Feature | How it works |
| --- | --- |
| **Track cash flow** | Record income, expenses and transfers across cash, bank, card and investment accounts. Transfers move money between accounts without inflating spending. |
| **Plan ahead** | Set monthly and yearly category limits, see alerts at 80% usage and get in-app card bill reminders seven days before payment is due. |
| **Automate entries** | Schedule one-off or recurring transactions. Artha catches up on missed entries when you reopen it. It never initiates bank payments. |
| **Capture the details** | Say “Coffee 120”, review the entry and attach a receipt. Add notes, custom categories and hashtags. |
| **Review spending** | Compare monthly cash flow, inspect spending by category and export filtered transactions as CSV. |
| **Track loans** | Record money lent or borrowed and log repayments separately from account balances. |

**Try it with a trip.** Tag the flights, hotel and meals with `#GoaTrip`. Filter by the hashtag, turn on **All dates** and save the view. You can review the whole trip across months while each purchase still counts toward its usual category budget.

Each ledger uses one currency. Choose INR, USD, EUR, GBP, CAD or AUD. Changing the currency relabels existing amounts without converting them.

## Quick start

### Run the web app

Install **Node.js 20+** and the **SQLite CLI** (`sqlite3` with JSON support). The web app has no npm dependencies or build step.

```sh
git clone https://github.com/i-m-mit/artha-finance.git
cd artha-finance
node server.mjs
```

1. Open [localhost on port 4173](http://127.0.0.1:4173) and explore the demo ledger.
2. Choose **Demo → Switch to personal**. Open **More → Accounts** to add an account and enter its opening balance.
3. Record a transaction and wait for **SQLite · Saved** before closing the app. Stop the server with Ctrl+C.

For a phone browser, see the [Safari and Home Screen instructions](docs/guide.md#on-iphone). The plain HTTP Wi-Fi preview is for demo data only.

### Run the iPhone app

Use a Mac with **Xcode 16+** and an **iOS 17+** simulator or device. Clone the repository as above and open the project from its root. If your checkout lacks the `ios/` folder, switch to the branch containing this README. The native app only needs the Node.js server for Mac sync.

```sh
open ios/Artha.xcodeproj
```

Select the **Artha** scheme, choose an iPhone simulator and press **⌘R**. Open **More → Explore demo** for sample data. For device signing, voice entry and app lock, see the [iPhone guide](ios/README.md).

### Move your ledger between devices

- **One-time transfer** — Export a JSON backup from the web app’s **Settings**, transfer it privately and choose **More → Restore backup** on iPhone. Restore replaces the selected ledger. CSV is for reports only.
- **Ongoing sync** — Follow the [trusted HTTPS setup](docs/guide.md#pairing-an-iphone-with-the-mac-database) and [native pairing steps](ios/README.md#backups-and-pairing). Initial pairing loads the Mac ledger onto the phone. Export any existing phone records first. If both devices change offline, sync pauses for review.

## Privacy and backups

> [!IMPORTANT]
> Artha is designed for one person on trusted devices. Keep the server on loopback unless you are setting up private network access. **Never expose it directly to the public internet.**

| Location | How records are stored |
| --- | --- |
| **Computer** | SQLite holds encrypted snapshots and five previous revisions. The default recovery key lives alongside the database. Back up the entire private directory, including `personal.key`, outside the repository. |
| **Browser** | IndexedDB holds an **unencrypted** offline copy and pending edits. Wait for sync before clearing browser storage. |
| **iPhone** | Local snapshots use iOS file protection. Pairing keys and PIN verification data live in the device Keychain. Export a backup before deleting the app. |
| **Exports** | JSON backups and CSV reports are **unencrypted**, even when amounts are hidden on screen. Keep them private. |

See [storage and recovery](docs/guide.md#storage-and-backups) and the [security policy](SECURITY.md) for details, including how to report a vulnerability privately.

## Development

The web client and native app share a ledger format. Both store amounts in integer minor units, such as paise, and exchange encrypted snapshots through the local server.

| Path | Purpose |
| --- | --- |
| [dist/](dist/) | Hand-written HTML, CSS and JavaScript, including ledger calculations, scheduling and offline storage |
| [server.mjs](server.mjs) · [sqlite.mjs](sqlite.mjs) | HTTP/HTTPS server, revision checks, SQLite storage and backups |
| [ios/Artha/](ios/Artha/) | SwiftUI screens, native ledger, charts, voice entry and sync |
| [ios/Tests/](ios/Tests/) · [ios/ArthaUITests/](ios/ArthaUITests/) | Native ledger checks, web compatibility tests and simulator workflows |

Run the JavaScript and SQLite tests from the repository root.

```sh
node --test
```

The [CI workflow](.github/workflows/ci.yml) runs web checks on Linux and macOS, tests encrypted ledger exchange between Swift and JavaScript, and builds the iPhone app for the simulator. See [native verification](ios/README.md#verification) to run those checks locally.

## Contributing

Bug reports, documentation improvements and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) for an isolated development setup. Use demo data in screenshots and reproductions. Keep personal ledgers, receipts, exports and pairing codes out of issues and commits.

## License

[MIT](LICENSE) © 2026 Mit Shah
