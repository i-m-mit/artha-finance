# Contributing to Artha

For development, use the demo workspace or an isolated test server. A different port alone separates browser storage, **not** the SQLite directory.

```sh
ARTHA_VAULT_DIR="$(mktemp -d)" PORT=4190 node server.mjs
```

Open [the test server](http://127.0.0.1:4190) in a fresh browser profile. Use synthetic data only. The temporary directory is not your normal ledger.

## Before opening a pull request

1. Run `node --test`. Add a regression test for changes to balances, schedules or persistence. Store monetary values in integer minor units.
2. For UI changes, check desktop and mobile widths in light and dark modes. If a cached asset changes, update the cache name in [dist/sw.js](dist/sw.js). New browser files must also be served by [server.mjs](server.mjs).
3. Check `git diff --cached --check` and `git diff --cached --name-only`. Keep personal records, exports, credentials, local settings and custom database directories out of Git.
4. Explain the change, how you tested it and any impact on existing data. Use the demo workspace for screenshots.

See [SECURITY.md](SECURITY.md) for sensitive reports.
