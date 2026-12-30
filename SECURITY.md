# Security and privacy

Artha is a **single-user application for a trusted computer**. The default server listens on loopback. The local recovery endpoint can provide the ledger key to clients on that computer. A PIN or passkey locks the interface, not the database, browser profile or operating system.

- Keep the database, backups and recovery key private. Although snapshots are encrypted, the default key is stored alongside the database. Protect the entire directory and use device encryption.
- IndexedDB, JSON backups and CSV exports can contain readable financial data. Screen masking does not redact exports, notes or photos. Browser speech recognition may send audio to its provider.
- Use trusted HTTPS for browser pairing. The native iPhone app also supports opt-in HTTP on trusted private IPv4 networks. The launcher enables this route with `ARTHA_PHONE_HTTP=1`. Ledger snapshots remain AES-GCM encrypted. The native HTTP client and server authenticate requests and responses with HMAC-SHA256 and a separate HKDF-derived key. Requests carry a random nonce and timestamp; the server rejects repeated nonces in memory, stale timestamps and outdated write revisions. HTTP still exposes timing, sizes and headers, and a network observer can disrupt sync. Use HTTPS on untrusted networks. Anyone with the pairing code and access to the server can read and replace the paired ledger. Do not expose the server directly to the public internet.
- Never publish a copy of your working directory as a ZIP. Git ignore rules do not protect manually created archives, previously tracked files or arbitrary custom data directories.

## Reporting a security issue

Use GitHub's private vulnerability reporting option if the repository has it enabled. Otherwise, ask the maintainer for a private contact channel without posting exploit details. Include the affected version, impact and a reproduction using synthetic data. Do not attach real ledgers, receipts, exports, keys, pairing codes or browser storage.
