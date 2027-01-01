# Artha for iPhone

Open `ios/Artha.xcodeproj` in Xcode 16 or later. Choose the Artha scheme and an iPhone simulator, then press ⌘R. For a physical phone, use the same signing team for Artha, ArthaShare and ArthaWidgets. To change the bundle ID, set the project-level `ARTHA_BUNDLE_ID` build setting. The app, extensions and Keychain groups derive their identifiers from it.

<img src="../docs/iphone-light.png" width="270" alt="Demo dashboard in light mode"> <img src="../docs/iphone-dark.png" width="270" alt="Demo dashboard in dark mode">

[Activity](../docs/iphone-activity.png) · [Budgets](../docs/iphone-budgets.png) · [Month picker](../docs/iphone-month.png)

## Explore

The first launch creates an empty personal ledger with a Cash account. **More → Explore demo** opens a separate year of sample activity. **Switch to personal** returns to your own ledger. Demo never syncs.

- **Overview** shows balances through the selected month and that month's income and expenses. Tap the month to jump to a date.
- **More → Accounts** shows individual balances for the selected month. Tap an account for its history or its pencil to change its name, type or opening balance. Negative opening balances represent debt.
- **More → Subscriptions** shows monthly and annual costs, trials, renewals and price history. To move an existing repeating expense, edit it in Schedules and turn on **Track as subscription**. [Subscription guide](../docs/guide.md#subscriptions).
- **+** records income, expenses and transfers. Tap Voice and say “Coffee 120”, or type it and tap Parse description. Review before saving. Voice requires microphone permission and a supported on-device speech model. Keyboard dictation works as an alternative. Add hashtags in the field or notes, and attach one photo from Photos. Tap a transaction to edit or delete it.
- **Activity** groups transactions by day, showing matching income minus expenses. Transfers do not affect the total. Search descriptions, notes, accounts, categories and hashtags. Expand Filters & saved views to combine filters, include all dates or save a view. CSV exports the matching transactions.
- **Budgets** sets monthly and yearly category limits. Overview shows alerts from 80% usage.
- **Insights** compares spending, net cash flow and the prior three months. Tap a cash-flow month or a spending category to inspect its transactions.
- **More** manages scheduled transactions, card reminders, loans, categories, tags, currency, appearance and app lock. Currency changes the label only. Repayments stay separate from account balances. Record card payments as transfers.

Future and repeating transactions are scheduled. Missed entries post when Artha opens or returns to the foreground. Pause or edit the next date to skip occurrences. Card reminders start seven days before the due date. No payments are initiated and no background posting or push notifications run while closed.

## Widgets

Open Artha once after installing. On the Home Screen, touch and hold an empty area, choose **Edit → Add Widget**, then search for **Artha**. Add each widget separately:

- **Monthly balance** opens Overview for the current month. Tap **+** for a new expense.
- **Spent today** compares seven days of expenses. Tap to see this month's expenses in Activity.
- **Quick entry** opens a new expense or the **Payment Inbox**. Its badge counts drafts awaiting review, not payments made.
- **Budget & renewals** compares spending in budgeted categories with monthly limits. Tap the ring for Budgets or the next seven days of renewals and trials for Subscriptions.

For Lock Screen shortcuts, touch and hold the Lock Screen, choose **Customize → Lock Screen**, then add **Add expense**, **Payment Inbox** or **Voice entry** below the clock. They show no financial amounts. Voice entry waits for you to tap **Start voice entry** in Artha. Shortcuts respect app lock and wait for an open editor to close. Nothing is saved just by tapping a widget.

The widget extension can read a device-only summary and a separate pending count, not your ledger, screenshots, drafts, PIN or pairing keys. **Hide amounts** or enabling **App lock** removes financial details from the summary. The pending count remains visible. Artha requests a refresh after changes; iOS controls when the display updates. Open Artha to post scheduled transactions, sync or refresh a new month.

## Import a transaction SMS

Use one completed INR bank or card alert at a time. Never share an OTP or PIN.

- In Messages, touch and hold the alert, choose **Copy**, then open your personal ledger in Artha and tap **More → Transaction SMS → Paste**.
- If the source app offers **Share** for text, choose **Artha → Send to Artha**, then open Artha.

Review the amount, date, description, account and category. Debits start as expenses and credits as income. For movements between your own accounts, choose **Transfer** and record only one side. Fill in missing details, then tap **Save**. If Artha can't identify a single INR transaction, add it manually.

Artha only processes text you share or paste, on your iPhone. It doesn't read your inbox or store the SMS body. **Cancel** keeps the proposed fields in the device-only Payment Inbox for later review on Overview or More. **Discard draft** removes them. A matching UPI reference can identify the same debit across SMS and screenshots. Always check for duplicates before saving.

## Share a UPI screenshot

In Photos or the screenshot preview, tap **Share → Artha** (look under **More** if needed). Share one successful outgoing payment at a time. Check the extracted details and tap **Send to Artha**. Open Artha, unlock if prompted, review the amount, date, account and category, then tap **Save**. Use a personal INR ledger. If the review is dismissed or another form is open, find pending payments on Overview or More.

Text recognition runs on the iPhone. Only the proposed fields, creation date and a fingerprint are queued in the device-only Keychain. Artha does not attach the screenshot or store the raw OCR text or payment reference. **Cancel** leaves a draft for later; **Discard draft** removes it. Saved expenses sync like other transactions. The app checks for repeat imports and flags same-day expenses with the same amount, but always verify the result against the original payment.

## Backups and pairing

The app keeps separate snapshots in Application Support with iOS complete file protection. Deleting the app can erase local records. **More → Export backup** saves an unencrypted JSON file compatible with the web app. Keep it private. **Restore backup** replaces the active ledger after confirmation. Restoring while paired also sends the restored ledger to your Mac. CSV cannot be restored.

Follow the [Mac setup](../docs/guide.md#pairing-an-iphone-with-the-mac-database) for trusted Wi-Fi HTTP or HTTPS. Open **More → On this iPhone** in personal mode. Enter the Mac URL with its port and the pairing code. Export pending records first. **Use iPhone records** previews transaction counts, then backs up the Mac database before replacing its ledger. **Use Mac records** replaces the iPhone ledger. Neither choice merges. Never publish the server or share the code.

The sync row shows the current status. Artha checks on save, on return and every 30 seconds while active. Offline edits stay in the local snapshot until synced. If both copies changed, export the iPhone copy before choosing the Mac version. Disconnect to keep the iPhone copy without syncing.

**More → App lock** sets a device-specific PIN with optional Face ID or Touch ID. When enabled, Artha automatically prompts for biometrics as soon as the lock screen appears, with PIN fallback if biometrics are unavailable, cancelled or unsuccessful. Artha covers the interface in the background and requires unlocking after one minute away. Returning resumes your screen, including an open draft, unless iOS terminated the app. A fresh launch or **Lock now** requires unlocking immediately. The eye button hides displayed amounts. Editing fields, photos, percentages and exports can still contain sensitive information. Pairing keys and PIN verification data are kept in the device Keychain and excluded from ledger exports.

## Verification

Run these from the repository root on macOS with Xcode, SQLite CLI and Node.js 20+.

```sh
swiftc ios/Artha/Ledger.swift ios/Artha/Sync.swift ios/Shared/UPIDraft.swift ios/WidgetShared/WidgetSnapshot.swift ios/Artha/WidgetBridge.swift ios/Tests/main.swift -o /tmp/artha-ledger-tests
node ios/Tests/interop.mjs /tmp/artha-ledger-tests
node --test
```

The test harness uses synthetic records and a temporary SQLite store. It exchanges encrypted demo snapshots between Swift and Web Crypto, checks that a stale write is rejected and runs the web validator on the result. It leaves the personal database untouched.

Press ⌘U on a simulator to test account creation, expense entry, relaunch, budget usage, navigation and workspace isolation. Before using personal records, check biometric unlock, voice, photo selection and pairing with a disposable ledger on your device.
