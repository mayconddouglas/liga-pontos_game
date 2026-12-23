# Security Spec — Liga Pontos (Firestore)

## 1. Data Invariants
1. Each save document lives at `/saves/{userId}` and belongs strictly to the authenticated, verified Google user with `request.auth.uid == userId`.
2. Unauthenticated users, unverified emails, and other authenticated users cannot read, list, create, update, or delete another user's save document.
3. Collection listing (`allow list`) is strictly denied on `/saves/{userId}` to prevent scraping or user enumeration.
4. No PII (email, phone, name, address) is stored in `/saves/{userId}`.
5. `userId` and `createdAt` are immutable after document creation.
6. `createdAt` (on create) and `updatedAt` (on create and update) must strictly equal `request.time`.
7. `card` must be a fixed-size list of exactly 3 entries, each either `null` or a strict `CardSlot` map with bounded numeric ranges and `s.size() <= 5000`.
8. `slot` must be an integer in `[0, 2]`, `best` in `[1, 99999]`, `hints` in `[0, 9999]`, `wal.{c,t,f}` in `[0, 9999999]`.
9. `cfg` must contain only the documented settings keys (`mv`, `sv`, `vib`, `anim`, `blind`, `vp`, optional `sawR`, `sawW`) with strict types and bounds.
10. Document root keys are strictly allowlisted (`hasAll` + `hasOnly` on create, plus `affectedKeys().hasOnly(...)` on update) — zero shadow fields allowed.

## 2. The "Dirty Dozen" Payloads (Expected: PERMISSION_DENIED)
1. **Cross-user read**: Authenticated as `uidA`, `GET /saves/uidB`.
2. **Collection list**: Authenticated as `uidA`, `LIST /saves`.
3. **Unauthenticated write**: No auth token, `CREATE /saves/uidA`.
4. **Unverified email write**: `email_verified: false`, `CREATE /saves/uidA`.
5. **Identity spoofing**: Authenticated as `uidA`, `CREATE /saves/uidA` with `userId: "uidB"`.
6. **Shadow field injection**: Valid save payload plus `"isAdmin": true` or `"extra": "x"`.
7. **ID poisoning**: `CREATE /saves/` with 200-char ID or invalid characters (`foo$bar`).
8. **Immutable field tampering**: `UPDATE /saves/uidA` changing `userId` or `createdAt`.
9. **Client-forged server timestamp**: `CREATE /saves/uidA` with `updatedAt: 2020-01-01T00:00:00Z` instead of `request.time`.
10. **Value poisoning (wallet/hints/best)**: `UPDATE /saves/uidA` with `wal: { c: 999999999, t: 0, f: 0 }` or `best: -1` or `hints: "lots"`.
11. **Array expansion attack**: `UPDATE /saves/uidA` with `card` containing 4 or 100 entries.
12. **Type poisoning in settings**: `UPDATE /saves/uidA` with `cfg.mv: 9999` or `cfg.vp: "max"` or `cfg.extra: true`.
