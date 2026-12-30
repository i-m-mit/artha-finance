# Using Artha

[Quick start](../README.md#quick-start) · [Storage and backups](#storage-and-backups) · [iPhone setup](#on-iphone)

## Start your ledger

1. Click **Demo → Switch to personal**. Demo records remain separate. INR is the default; Settings can change the display currency but does not convert values. Use one currency throughout a ledger.
2. In **More → Accounts**, add each bank account or card and set its balance immediately before the first transaction you plan to record. Use a negative balance for outstanding debt. Click an account to see its history.
3. Choose **Add transaction**. Enter positive amounts and select income, expense, or transfer. Use transfers for moving funds between accounts, including paying down an already recorded card purchase. Click a transaction to edit or delete it.
4. In **Budgets**, set monthly and yearly limits by category. Changing a limit applies it to every period of that type.
5. Choose a month to see its income, expenses, and end-of-month balance, including any previously posted future-dated records. Select a bar or category to inspect transactions.

**Transactions** (called **Activity** on iPhone) groups matching entries by day, newest first. Each day shows income minus expenses for the visible entries. Transfers are listed but do not change the net total.

## Hashtags

Use the **Hashtags** field on any transaction, e.g. `#GoaTrip, family`, or type `#GoaTrip` in its note. Tags are case-insensitive and can contain letters, numbers, underscores, and hyphens. To remove a tag, delete it from the field or note where you added it.

Click a hashtag or choose it under **Transactions → All hashtags** for an exact match. Check **All dates** to follow a trip across months. Search also accepts partial hashtags. CSV includes a Hashtags column, and backups preserve tags and notes.

## Storage and backups

Upgrading from Folio? Artha reuses the existing `.folio-data/` directory and `folio.sqlite` file when the new paths do not exist. Existing browser records and settings remain in place. The server prints the active database path at startup. Use that directory for backups. New installations use the names below.

**Personal mode on your Mac uses SQLite.** Start Artha and open the original address (http://127.0.0.1:4173 or http://127.0.0.1:4174). Switch to personal. The first time, the app migrates this browser's old personal data. Wait for **SQLite · Saved** before closing. If the server already has different data, neither copy is automatically replaced: export the browser copy and review **Sync & backups** first. Open each old browser address separately to access its local data. Demo data and security preferences remain browser-specific.

- Both launchers share the private `.artha-data/` directory by default. Set `ARTHA_VAULT_DIR` to use a different location, including the directory from a previous encrypted sync installation. Existing encrypted vault files are imported on first read and not removed.
- `artha.sqlite` stores encrypted ledger snapshots (including receipts), not separate plaintext rows per transaction. It keeps the current revision and five previous revisions per ledger. Writes use SQLite transactions and reject stale versions. A standalone `artha.sqlite.bak` is refreshed after successful writes. Keep an independent copy of the whole directory, **including personal.key**, on another drive. If replacing a corrupt database, stop both servers first, preserve the original directory and copy the backup over the database. The database alone is not enough to decrypt records. For older manually paired ledgers, retain the original pairing code too.
- The Mac key is available to browsers through the loopback-only endpoint. Use a trusted Mac and user account. Protect the directory like any sensitive file; anyone with the key and database can read your data. The app lock covers the browser interface, not other local users.
- IndexedDB caches an unencrypted offline copy and pending changes. If the status says pending, keep this browser's data intact until SQLite confirms the save. A new browser can recover a saved Mac ledger by opening personal mode. A new phone will need pairing again. The browser cache, pairing code and exported JSON are sensitive.

Use **Settings → Export backup** regularly. Keep the JSON file private. **Restore backup** replaces the selected workspace after confirmation. To export just the filtered transactions, use **Transactions → CSV**; CSV is not a restorable backup.

## On iPhone

- **Same-Wi-Fi preview:** double-click [Start Artha Phone.command](../Start%20Artha%20Phone.command) in Finder, or run `HOST=0.0.0.0 PORT=4174 node server.mjs`. Keep the Mac awake and Terminal open. On the same trusted Wi-Fi, open the printed LAN address (not 127.0.0.1) in Safari. The Mac may ask to allow incoming connections. This serves the app files, not your Mac browser's transactions. The address can change with Wi-Fi. In Safari, plain HTTP is for sample data only; it does not support offline caching, app lock or sync.
- **Home Screen:** in Safari use Share → Add to Home Screen → Open as Web App → Add. Open Artha from the new icon before entering or restoring records. The installed app may have a different storage area from Safari. Use HTTPS with a trusted certificate for regular use. After the first successful HTTPS load, the service worker caches the app shell for offline use. For app updates, bump the cache name in [sw.js](../dist/sw.js) and close all open app windows.
- **Transfer existing data:** export from the original Mac browser and URL. Send the JSON privately via AirDrop or Files. On iPhone, switch to personal, then use Settings → Restore backup. Restore replaces the selected ledger; it does not merge data.

## Subscriptions

Open **More → Subscriptions → Add subscription** on web or iPhone. Enter the price per billing cycle and the next renewal date. For a free trial, select **Free trial** and set the first paid date. Overview shows renewals and trial expiries up to seven days ahead. Artha records an expense on the first charge date and each renewal, catching up when reopened.

Already scheduled the payment? Edit the recurring expense in **More → Schedules**, enable **Track as subscription** and save. This moves the same schedule, keeping its next date and past expenses. Do not add a second schedule.

Monthly and annual estimates use current active rates, including the future price of trials. They do not forecast exact calendar charges. **Price history** tracks the initial rate and changes to the amount or billing cycle from the day you start tracking. Editing a rate does not change posted expenses.

Pause to stop posting temporarily. Before resuming, edit the next date to skip missed payments or confirm catch-up. Cancelling stops future entries and keeps past expenses and price history. Plans with an end date move to **Cancelled** after the final charge. **Artha does not cancel services or payments with the provider.**

## Schedules, insights and other tools

- **Add transaction → Repeat** or **More → Schedules**: one-off future dates, daily, weekly, fortnightly, monthly, quarterly and yearly. Past occurrences catch up immediately, including on resume; edit the next date first to skip missed periods. A short month uses its last day without changing the original day. The end date is inclusive. Deleting a schedule keeps posted transactions. No money is moved at your bank.
- **Budgets** uses calendar months and years. Overview shows in-app alerts starting at 80%. **More → Card bills** reminds you from seven days before the due date until marked paid. These are not push notifications. Due transactions are processed while open and on return; there is no background service while closed.
- **Insights** calculates spending changes, net cash flow, three-month averages and category concentration locally, without an AI service. **More → Loans** is a separate ledger for lending, borrowing and repayments; it does not change account balances.
- **More → Categories / Tags** manages labels and lists transactions. Rename updates existing references. Tags can also be created while logging entries. **Transactions → Save view** stores filters, including hashtag, search and All dates. Use the edit icon to rename, replace or remove a view.
- **Voice** in the transaction editor accepts a phrase like “Coffee 120”. Check the suggested amount and category before saving. Browser speech recognition may use an external service. If unavailable, use keyboard dictation in Name and tap Voice to parse. Attach one image per transaction. Images are resized and stored with the ledger; browser storage is limited, so export regularly.
- **Privacy:** the eye icon masks displayed amounts, not percentages, focused inputs, photos or exports. Settings includes dark mode and a device-specific PIN screen, plus optional platform passkey verification where supported. Biometrics depend on device, browser and domain. This deters casual viewing, not access through developer tools or the underlying storage. With app lock enabled, returning after a minute away requires unlocking. Shorter switches keep your place without a prompt. **Lock now** and fresh launches lock immediately. Open drafts survive switching, but not a reload or termination.

## Pairing an iPhone with the Mac database

### Native iPhone app on trusted Wi-Fi

1. Export any unsynced records on both devices. If the iPhone has the latest data, use **More → Export backup**. Do not restore an older file over it.
2. Double-click [Start Artha Phone.command](../Start%20Artha%20Phone.command), or run `ARTHA_PHONE_HTTP=1 HOST=0.0.0.0 PORT=4174 node server.mjs`. Keep the Mac awake and the launcher open. Allow incoming connections if prompted.
3. On the **Mac**, open [http://127.0.0.1:4174](http://127.0.0.1:4174) in personal mode. Wait for **SQLite · Saved**, then choose **Settings → Sync & backups → Show pairing code**. Keep the code private. Close the dialog after copying it so the browser can refresh.
4. On the **iPhone**, open **More → On this iPhone** in personal mode. Enter the **iPhone sync** URL printed by the launcher for the Mac’s Wi-Fi address (not 127.0.0.1) and the code. Allow Local Network access.
5. Choose **Use iPhone records** if the phone is current. Review both transaction counts, then **Back up Mac and use iPhone**. The server saves a separate encrypted `*.before-phone-*.bak` SQLite snapshot before replacing its ledger. If backup fails or the reviewed revision changed, the replacement stops. The backup does not include pending edits in a browser tab. **Use Mac records** does the reverse and replaces the iPhone ledger. Neither option merges.
6. Check for **Synced with Mac** and compare the totals. If the Mac address changes, export pending edits, disconnect and reconnect with the new address. Select the device with the latest records.

The native HTTP option accepts private IPv4 addresses only (10/8, 172.16/12, 192.168/16) on the phone and the Mac. Use the same trusted network, keep both clocks within two minutes and never forward the port. This route uses the Mac’s personal key, not a legacy manually created vault. HTTP does not hide traffic metadata. The browser preview over LAN HTTP cannot pair or sync.

### Trusted HTTPS (native app or Safari)

For HTTPS, keep the desktop server running on loopback, then run a second server using a certificate and key trusted by your iPhone, on the same Mac and database directory:

```sh
HOST=0.0.0.0 PORT=4443 ARTHA_KEY=/path/to/key.pem ARTHA_CERT=/path/to/cert.pem node server.mjs
```

Use the certificate hostname with HTTPS and port 4443. Do not expose this server to the public internet. On the Mac, open the loopback address in personal mode and choose **Settings → Sync & backups → Show pairing code**. In the native app, follow steps 4–6 above with the HTTPS URL. In Safari, switch to personal, open **Sync & backups**, enter the code and connect. Protect the code: anyone with it and server access can read and replace the ledger. An existing local ledger is not automatically merged. Export it before accepting a replacement.

Sync runs on save, on return to Artha and every 30 seconds while open. When two devices edit offline, automatic sync pauses. Export the local changes before choosing whether to load the server version. Disconnecting a phone keeps its local copy. No external hosting, certificates or cloud accounts are configured automatically.
