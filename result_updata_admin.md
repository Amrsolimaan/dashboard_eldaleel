# Upgrade Guide — Existing Dashboard → License Entitlement Control

> **Audience:** the existing, separate Dashboard project (outside this repository).
> The Dashboard already implements the previous licensing system and only needs the **additional** work described here to become fully compatible with the final Flutter License Entitlement Control implementation (Phases 0–8 of `plan_per_con.md`).
>
> **Source of truth:** this guide is generated from the **final implementation** in this repository, not from the plan documents. The authoritative files are:
> - `lib/features/licensing/data/entitlement_keys.dart` — the key catalog (client-side contract).
> - `lib/features/licensing/data/license_permissions.dart` — block model + signature verification (exact rules).
> - `lib/features/licensing/data/license_api_service.dart` — how responses are parsed/rejected.
> - `lib/features/licensing/data/license_models.dart` — `ActivationResponse` / `CheckResponse` field contract.
> - `lib/features/licensing/presentation/cubit/licensing_cubit.dart` — rule 10.2 merge + backfill + upgrade path.
> - `supabase/functions/check/index.ts` — the reference server implementation of signing + backfill.
> - `supabase/migrations/0003_license_permissions.sql` — the required database columns.
>
> The Flutter client is **already shipped**. Everything below is what the Dashboard must do to interoperate with it. The Dashboard must not be rebuilt from scratch — it only needs these deltas.

---

## Overview of the new permission system

The new system makes each license (installation) carry an **entitlement set**: an explicit, server-signed list of *granted feature keys*. The Flutter app is **deny-by-default**: any feature whose key is not in `granted_keys` is blocked, with no bypass for anyone (including the General Manager — the license layer has no GM bypass; the existing role-permission layer is untouched and still applies on top).

Key concepts:

- **Entitlement Key** — a dotted string (`pos`, `settings.system`, `reports.employee`, …) identifying one screen or sub-tab.
- **granted_keys** — the ONLY keys allowed for an installation.
- **schema_version** — the version of the key-catalog *shape* (currently `1`).
- **permissions_version** — a monotonic number on the license row, bumped by the Dashboard on **every** edit.
- **permissions_updated_at** — the timestamp of the last Dashboard edit.
- **signature** — HMAC-SHA256 over a canonical form; the Flutter client verifies it before trusting any block.

Data flow that the Dashboard participates in:

1. **Activation time** — the Dashboard picks the granted keys, writes them to the license row, and the `/activate` function returns them to the client as a signed block.
2. **Later edits** — the Dashboard edits the keys, bumps `permissions_version`, updates `permissions_updated_at`. The client picks the new block up on its **next online `/check`** (startup only — there is no live polling).
3. **Every online `/check`** — the (already-updated) `check` Edge Function re-signs the stored block and serves it; the client applies the no-downgrade rule (rule 10.2) and persists.

The Dashboard is **not** responsible for signing the block at edit time and storing the signature in the database — `/check` re-signs at serve time. However, the Dashboard **is** responsible for (a) generating a valid signature when the `/activate` function must return a signed block immediately, and (b) writing the `permissions` JSONB + monotonic `permissions_version` + `permissions_updated_at` on the row. See [Signature generation requirements](#signature-generation-requirements).

---

## Database changes required

**Why:** the Flutter client's startup `/check` `SELECT`s the new columns; the Dashboard must write them.

Apply `supabase/migrations/0003_license_permissions.sql` against the live Supabase project (it is a draft — review and run manually, per the repo's convention). It adds three columns to the existing `licenses` table:

```sql
alter table licenses
  add column if not exists permissions          jsonb,
  add column if not exists permissions_version  bigint not null default 0,
  add column if not exists permissions_updated_at timestamptz;

create index if not exists idx_licenses_permissions_version
  on licenses (permissions_version);
```

- `permissions` — JSONB `{ "schema_version": 1, "version": N, "granted_keys": ["pos", "..."] }`.
- `permissions_version` — `NOT NULL DEFAULT 0`. **`0` is the legacy sentinel**: a row with `0` (or NULL `permissions`) is treated as "predates the permission system".
- `permissions_updated_at` — `timestamptz`, `NULL` for legacy rows.

**Ordering constraint:** `0003` must be applied **before** the updated `check` function is deployed (the function reads the three columns; a missing column fails the query). The updated `check` function is already written in this repo.

No other tables change. `backup_drive_folders`, `backup_records`, `license_trials`, and `activation_history` are untouched.

---

## License activation changes

**Why:** the Flutter client's `ActivationResponse` now parses two new fields — `permissions` (a signed block) and `permissions_updated_at` (a top-level timestamp). The client stores the returned block into the encrypted `license.dat` and enforces it immediately. See `ActivationResponse.fromJson` (`license_models.dart`).

The activation flow becomes: Dashboard chooses granted keys → passes them to the `/activate` function → the function stores them on the row and returns them signed.

**What the Dashboard must change:**

1. The activation form/flow must collect an **entitlement selection** (a set of granted feature keys) at the same time the license is issued — no more "issue a key with no feature list".
2. The activation request the Dashboard sends to `/activate` must include the entitlement block. Contract with the `/activate` function (which must also be updated — see [Activation endpoint changes](#activate-endpoint-changes)):
   - The function stores the block on the row: `permissions = { schema_version, version, granted_keys }`, `permissions_version = 1` for a fresh activation (or `previous + 1` for a re-activation), `permissions_updated_at = now()`.
   - The function returns, in its success response:
     - `permissions`: `{ schema_version, version, granted_keys, signature }`
     - `permissions_updated_at`: ISO-8601 timestamp
3. A re-activation (same license re-issued / re-sent) must **regenerate** the entitlement: write a fresh block and bump `permissions_version` again — the Dashboard's re-send is the mechanism the support flow uses to push new permissions to a client that can't reach `/check` mid-session.

**Critical compatibility detail:** if `/activate` returns a `permissions` block that is malformed **or** carries an invalid signature, the Flutter client treats the **entire activation as failed** (`SERVER_ERROR` — "استجابة غير صالحة من السيرفر"). Activation does not have the lenient "deny-all but keep license" path that `/check` has. The block must be structurally complete and correctly signed on the very first activation response.

---

## License editing changes

**Why:** rule 10.2 (see [Flutter compatibility requirements](#flutter-compatibility-requirements)) lets the client upgrade its local permissions only when the server version is genuinely newer. Every Dashboard edit must therefore be accompanied by a monotonic `permissions_version` bump, or the client will silently keep its old block.

**What the Dashboard must change:**

1. The existing license edit flow (change customer, extend expiry, revoke, …) now also lets the admin **edit the granted feature set**.
2. Every edit that changes `granted_keys` must:
   - Rewrite `permissions` (`granted_keys` + `schema_version`).
   - Set `permissions_version = <old value> + 1` (or `1` if it was `0`).
   - Set `permissions_updated_at = now()`.
3. Edits that do **not** touch the entitlement (e.g. only the expiry date) do **not** need to bump `permissions_version`. (Bumping is harmless but unnecessary; the version exists solely to order entitlement changes.)
4. The edit must also trigger a fresh signed block to be served. Since `/check` re-signs at serve time from the row, no stored-signature update is needed on the Dashboard side — but see the `/activate` requirement above for the **activation** response, which signs at response time.

---

## Permission management changes

**Why:** the Dashboard is the authority that decides which features each license gets (per `plan_control.md` §1.3: "السيرفر هو مصدر الحقيقة").

**New UI surface the Dashboard must add:**

1. A permission picker on the **activation** flow (see above).
2. A permission editor on the **license detail / edit** page (see above).
3. The picker must expose exactly the 21 catalog keys below, grouped sensibly (main screens / settings sub-tabs / reports sub-tabs). Suggested grouping matching the client's mental model:
   - **Main pages:** pos, products, inventory, suppliers, shifts, employees, payroll, customers, offers, reports, settings
   - **Settings sub-tabs:** settings.restaurant, settings.employees, settings.financial, settings.permissions, settings.system, settings.inventory, settings.suppliers, settings.fingerprint
   - **Reports sub-tabs:** reports.employee, reports.expenses

**Business rules the Dashboard must implement:**

- **Deny-by-default semantics must be clear in the UI:** everything unchecked = everything blocked. Pre-checking all 21 keys is the "fully open" equivalent of a legacy license.
- **Hierarchy awareness:** `settings.*` sub-tabs require the parent `settings` key to even be reachable (the client's sidebar hides the whole Settings tab without `settings`); granting a `settings.*` child without `settings` grants nothing reachable. The Dashboard should warn on this combination (not block it).
- **No GM concept here:** the entitlement layer has no "admin" escape hatch; the Dashboard should not try to model one.

---

## Permission catalog that must exactly match Flutter

**Why:** the client is deny-by-default and its catalog is compiled in. Any key the Dashboard grants that the client doesn't know is simply never enforced/reachable; any key the client enforces but the Dashboard can't express makes that feature permanently locked for every new license.

The **single source of truth** on the Flutter side is `EntitlementKeys` (`entitlement_keys.dart`). The catalog is also mirrored in `supabase/functions/check/index.ts` (`ALL_ENTITLEMENT_KEYS`). The Dashboard's catalog must be **byte-identical** to both.

`schema_version = 1` and the complete catalog (21 keys):

| Key | Feature |
|---|---|
| `pos` | نقطة البيع (POS) — main tab 1 |
| `products` | الأصناف (Products) — main tab 2 |
| `inventory` | المخزون (Inventory) — main tab 3 |
| `suppliers` | الموردون (Suppliers) — main tab 4 |
| `shifts` | الورديات (Shifts) — main tab 5 |
| `employees` | الموظفون (Employees) — main tab 6 |
| `payroll` | الرواتب (Payroll) — main tab 7 |
| `customers` | العملاء (Customers) — main tab 8 |
| `offers` | العروض (Offers) — main tab 9 |
| `reports` | التقارير (Reports) — main tab 10 (parent) |
| `settings` | الإعدادات (Settings) — main tab 11 (parent) |
| `settings.restaurant` | 🏪 معلومات المنشأة |
| `settings.employees` | 👥 الموظفون |
| `settings.financial` | 🏦 المالية |
| `settings.permissions` | 🔐 الصلاحيات |
| `settings.system` | ⚙️ النظام |
| `settings.inventory` | 📦 المخزون |
| `settings.suppliers` | 🚚 الموردون |
| `settings.fingerprint` | 👆 البصمة |
| `reports.employee` | تقارير الموظفين |
| `reports.expenses` | تقارير المصروفات |

**Bump `schema_version` only when the key set itself changes** (add/remove/rename). When it does, the new value must land simultaneously in the Dashboard, `check/index.ts`, and the Flutter client on its next app release — old clients ignore blocks with an unknown `schema_version` at check time (rule 10.2), so a mismatch is safe but means no permission changes take effect for them.

---

## JSON structure that the Dashboard must generate

**The stored `permissions` JSONB** (written by the Dashboard; the `version` value must equal the `permissions_version` column):

```jsonc
{
  "schema_version": 1,
  "version": 7,
  "granted_keys": ["pos", "products", "inventory", "settings", "settings.system"]
}
```

**The signed block on the wire** (what `/activate` returns and what the client parses) is the same object **plus** a `signature`:

```jsonc
{
  "schema_version": 1,
  "version": 7,
  "granted_keys": ["pos", "products", "inventory", "settings", "settings.system"],
  "signature": "<hex HMAC-SHA256 — see signature rules>"
}
```

Optionally the block may also carry an `updated_at` ISO-8601 string (`LicensePermissions.fromJson` reads it if present) — the current server serves the timestamp separately via `permissions_updated_at` instead, which is sufficient.

**Separate top-level response fields** the client reads (both `ActivationResponse` and `CheckResponse`):

```jsonc
{
  "success": true,
  "license_id": "…",
  "jwt_token": "…",
  "customer_name": "…",
  "expires_at": "…",
  "permissions": { "schema_version": 1, "version": 7, "granted_keys": ["…"], "signature": "…" },
  "permissions_updated_at": "2026-08-05T12:00:00Z"
}
```

Field requirements:

- `schema_version` — `int`. **Must be `1` today** (see compatibility note in [Catalog section](#permission-catalog-that-must-exactly-match-flutter)).
- `version` — `int`, equal to the `permissions_version` column.
- `granted_keys` — array of strings; only valid catalog keys.
- `signature` — lowercase-hex HMAC-SHA256 (see below).
- `permissions_updated_at` — ISO-8601 UTC; `null` for legacy licenses.

---

## permissions_version lifecycle

- **Start value:** `0` (column `DEFAULT 0`). A row at `0` / NULL `permissions` is a **legacy** license.
- **Fresh activation:** the Dashboard writes the first explicit block with `permissions_version = 1`.
- **Every entitlement edit:** `permissions_version = <previous> + 1`. It must be strictly increasing per row — never re-used, never reset.
- **Re-activation / re-send:** bumps again (`previous + 1`), writing a fresh block.
- **Server authority at check time:** `/check` treats the **column** `permissions_version` as the authoritative version and re-signs the block using it (the block's own `version` field is informational on the row). Keeping both equal on the row is therefore required for consistency.
- **Client consumption (rule 10.2):** the client adopts a server block only when `server.version > local.version`. Equal or older → the client keeps its local block. So if the Dashboard ever fails to bump, edits silently never apply to that installation.

**Why the client's own backfill block uses `version: 0`:** legacy licenses get a locally-constructed full-grant block at `version 0`; the very first real server block (version ≥ 1) then wins the merge on the next online check. This is by design — a Dashboard-written block must never be version `0` for an edited license (a `0` block would not upgrade a client sitting on the `0` full-grant backfill, and — worse — a `0` full-grant block would make an edited license look fully open to the client).

---

## permissions_updated_at behavior

- **Set:** at activation (`now()`) and on every entitlement edit (`now()`).
- **Served:** `/check` returns it verbatim in `ACTIVATED` responses; `null` for legacy backfill and for trial responses.
- **`/activate`:** must also return it (the client parses `ActivationResponse.permissionsUpdatedAt`).
- **Client use:** informational (parsed into the response model and stored with the block) — it does not drive the merge decision. The merge decision uses `version` only. Still, keep it accurate: the Dashboard's edit log / audit trail can rely on it, and the value stored on the row is what the client eventually sees.
- **Time zone:** store UTC (`timestamptz`); emit ISO-8601 with `Z` (the client uses `DateTime.tryParse`, which accepts ISO-8601).

---

## Signature generation requirements

**Why:** the Flutter client verifies the `signature` of every block it accepts — `LicensePermissions.fromJson` computes the expected signature from the parsed fields and throws `InvalidPermissionsSignatureException` on mismatch. A block with the wrong signature is never trusted: on activation it fails the whole activation; on `/check` it degrades to a **deny-everything** block (the license stays valid, but nothing is granted).

**Who signs:** the server (the `/activate` function and the `/check` function). The Dashboard's job is:
- To produce the *content* (schema_version/version/granted_keys), and
- Where the Dashboard itself drives `/activate` directly (not via a server intermediary), to generate the signature for the activation response using exactly the rules below.

**The secret.** The shared HMAC key is derived identically in the client, `check`, and `backup-metadata`:

```
secret = hex(SHA256("ElD4al33lP0S"))  truncated to the first 32 hex characters
```

Dashboard rule: keep the literal `ElD4al33lP0S` **server-side only** (env var / secret store). Never expose it to the browser or to any non-server code path.

**Canonical string (single source of truth).** The client's implementation, `LicensePermissions.canonicalForm`:

```
canonical = "schema_version=<schemaVersion>|version=<version>|keys=<granted_keys sorted alphabetically, joined by ','>"
```

- Keys are sorted **alphabetically** (for these ASCII keys, plain lexicographic string sort).
- Empty set → `keys=` (trailing empty list).
- Example with `schema_version=1, version=7, keys=[pos, products, inventory, settings, settings.system]`:
  `schema_version=1|version=7|keys=inventory,pos,products,settings,settings.system`

**Signature.**

```
signature = lowercase-hex( HMAC_SHA256( utf8(canonical), utf8(secret) ) )
```

**Verification.** The client compares constant-time (byte-safe, timing-resistant) against the received `signature`.

The reference implementation to copy from is `signPermissionsBlock()` in `supabase/functions/check/index.ts` (the exact `crypto.subtle` usage + hex encoding). Use it verbatim for the `/activate` response signing.

---

## HMAC / canonical string rules

Repeated here compactly so the Dashboard can implement against this one list:

1. Secret: `hex(SHA256("ElD4al33lP0S")).substring(0, 32)` — lowercase hex input to substring; the result is the raw HMAC key string.
2. Canonical: `schema_version=<v>|version=<n>|keys=<sorted(keys).join(",")>` — no spaces, `|` separators, `<`/`>` are placeholders.
3. Sort keys alphabetically **before** joining — sorting the set once.
4. HMAC-SHA256 over the UTF-8 bytes of the canonical string, keyed by the UTF-8 bytes of the secret.
5. Output as **lowercase hex**.
6. No line breaks, no JSON pretty-printing, no reordering — the client recomputes exactly this string from the JSON fields it parsed, so the Dashboard/server must produce the signature over exactly the same string the client will reconstruct.
7. The signature covers `schema_version`, `version`, AND `granted_keys` — changing any of them invalidates it.
8. Time-of-check is always against a freshly-signed block; do **not** store a signature in the DB and trust it later (the row's `permissions` JSONB needs no signature — `/check` re-signs every response).

---

## /activate endpoint changes

The `activate` Edge Function has no source in this repo (deployed server-side only). It must be updated to:

1. **Accept** the entitlement from the Dashboard's activation request: fields `permissions.schema_version` and `permissions.granted_keys`.
2. **Store** it on the license row:
   - `permissions = { schema_version, version, granted_keys }` (block `version` == the column value below),
   - `permissions_version = 1` (fresh) or `previous + 1` (re-activation),
   - `permissions_updated_at = now()`.
3. **Return** a signed block: `permissions = { schema_version, version, granted_keys, signature }` + `permissions_updated_at`, reusing the exact signing helper shape from `check/index.ts` (`canonicalPermissions` + `hmacSha256Hex` + `getAppSecret`).
4. **Never** return a block with a mismatched signature or a missing `granted_keys` array — the client rejects the whole activation response on any structural or signature failure.
5. Existing failure modes (`INVALID_KEY`, `ALREADY_USED`, `HW_MISMATCH`, `TOO_MANY_ATTEMPTS`, `EXPIRED_REQUEST`, …) are unchanged. `activation_history` / `backup_drive_folders` behavior is unchanged.

---

## Dashboard validation rules

The Dashboard must validate before writing/returning a block:

1. **Key validity:** every `granted_keys` entry must be one of the 21 catalog keys. Unknown keys → reject the input (or strip with a warning) — a typo like `setting.system` silently locks that feature.
2. **schema_version:** must be the current catalog version (`1`). Reject otherwise.
3. **version / permissions_version:** must be the previous value `+ 1` (activation: `1`; re-activation: `previous + 1`). Never write a lower or equal version on an edit (the client would ignore it).
4. **Duplicate keys:** de-duplicate before sorting/signing (a duplicate would not break the signature but would bloat the block and can confuse audits).
5. **Parent/child consistency (warn, not block):** granting `settings.*` or `reports.*` children without the parent key yields nothing reachable — surface a warning.
6. **No downgrade surprises:** if the admin removes keys, that's legitimate (revocation) — but be aware it applies on the client's next online check, not instantly, and the Dashboard should reflect that in its UX copy.
7. **Sorting determinism:** always sort `granted_keys` before generating the canonical string; the client re-sorts on its side, so an unsorted stored list is still verified correctly — but the Dashboard should store sorted for consistency and diff-ability.

---

## Legacy-license compatibility rules

Existing licenses (activated before this system) have `permissions_version = 0` and `permissions = NULL`.

**The Dashboard must NOT:**

- Treat those rows as broken or force an immediate entitlement selection on them.
- Run any destructive backfill that would revoke them. (The design decision — `plan_control.md` §11.1 — is **"old licenses stay fully open"**.)

**What happens automatically:**

- At check time, `/check` serves legacy rows the **full catalog** as a signed block (`permissions_version` column value `0`). The client therefore treats a legacy installation as fully open until the first explicit Dashboard edit.
- Locally, a legacy `license.dat` with no `permissions` field gets the same full-grant treatment (`LicensePermissions.fullGrant()`, self-signed, `version 0`).

**What the Dashboard should do:**

- Optionally offer an "upgrade this license to explicit permissions" action that writes the full 21-key block at `permissions_version = 1` — this makes the row explicit without changing what the customer can reach.
- The **first real entitlement edit** is the point of no return: it writes an explicit block (deny-by-default beyond it) and bumps the version. The Dashboard should confirm clearly before doing this to a legacy customer, since it changes their feature set going forward.

---

## Trial compatibility rules

Trials are unaffected by Dashboard changes — by design (`plan_control.md` §15 س2 default):

- `/check` issues trials (3 days, server-side, `license_trials` table) and returns the **full catalog** as a signed block at `permissions_version = 0`.
- The client stores trial grants separately (`LocalTrialData` — never a fake `licenseId`).
- The Dashboard must **not** write entitlements for trial rows (there are none — trials are keyed by `hw_fingerprint`, not by a `licenses` row, and there is no permission-editing surface for them).
- Do not display trial rows in the license entitlement editor, and do not let activation flows for trial-based devices inject permissions.

---

## Flutter compatibility requirements

The client is already implemented. The Dashboard must satisfy these exact contracts:

1. **Response parsing is strict.** The client casts `schema_version`/`version` as `int`, `granted_keys` as `List<String>`, `signature` as `String`. Any structural error in a returned block surfaces as a failed activation (`SERVER_ERROR` on `/activate`) or a failed check.
2. **Check-time signature failure is permissive-but-locking:** an invalid-signature block on `/check` degrades to **deny-everything** — the license survives but the installation loses all features. Never send a block you cannot sign correctly.
3. **Rule 10.2 (no downgrade):** the client adopts a server block only when `server.version > local.version`; equal/older keeps local; unknown `schema_version` keeps local. ⇒ Always bump `permissions_version` on edits.
4. **Backfill interplay:** the client's local full-grant backfill is `version 0`; the first server block with `version ≥ 1` replaces it. An edited license must therefore be `≥ 1`.
5. **Enforcement points** (so the Dashboard can reason about impact): sidebar filter + main tab gates (`LicenseGate` on `_TabView`, Dashboard tab 0 always open), settings sub-tabs (`FeatureGuard`), reports sub-tabs. The role-permission layer is unchanged and still gates on top.
6. **Upgrade («ترقية») path:** the client has a Settings > System "upgrade" action that re-runs `/check` online and persists the latest block without re-activation (preserving `licenseId`). This is exactly how a permissions edit reaches an already-running client — no Dashboard action needed beyond the edit itself.
7. **No schema changes on the client side:** the client reads the block only from `licenses` columns via `/check` and `/activate`; there is no client DB migration the Dashboard must account for.
8. **Keep the secret derivations identical:** the three consumers (`license_permissions.dart`, `license_api_service.dart`, `backup-metadata`, `check`, and the Dashboard's server) must all derive the key the same way. The clones are deliberate and documented — changing one without the others breaks signature verification everywhere.

---

## Migration checklist for the existing Dashboard

Ordered, executable checklist:

- [ ] **1. Database:** apply `0003_license_permissions.sql` to the live Supabase project (before deploying the updated `check` function).
- [ ] **2. Catalog:** add the 21-key `ALL_ENTITLEMENT_KEYS` constant, byte-identical to `supabase/functions/check/index.ts` and `entitlement_keys.dart`. Pin `schema_version = 1`.
- [ ] **3. Signing:** implement `canonicalPermissions()` + `hmacSha256Hex()` + secret derivation (`hex(SHA256("ElD4al33lP0S")).substring(0,32)`) server-side, copied from `check/index.ts`.
- [ ] **4. Activation:** add the entitlement picker; send `schema_version` + `granted_keys` with the activation; update `/activate` to store `permissions`/`permissions_version`(1)/`permissions_updated_at` and return the signed block + `permissions_updated_at`.
- [ ] **5. Edit:** add the entitlement editor to the license detail/edit page; on save write `permissions`, bump `permissions_version` (`previous + 1`), set `permissions_updated_at = now()`.
- [ ] **6. Validation:** implement the validation rules (valid keys, schema_version, monotonic version, dedupe, sort, parent/child warning).
- [ ] **7. Legacy handling:** confirm legacy rows (`version 0` / NULL permissions) are displayed as "fully open" and not broken; add an optional "make explicit" action; warn before the first edit that locks the feature set.
- [ ] **8. Trial handling:** confirm no trial rows appear in the entitlement editor and nothing writes entitlements for them.
- [ ] **9. Server deploy order:** `supabase db push` (0003) → `supabase functions deploy check` → deploy updated `activate` → deploy the Dashboard. `backup-metadata` unaffected but shares the secret — re-verify it derives the same key.
- [ ] **10. End-to-end verification:** activate a brand-new license with a restricted key set in the Dashboard → confirm the client shows only those features; edit the set → confirm the next online `/check` (or the Settings > System upgrade action) applies it; verify a legacy license stays fully open; verify a revoked/edited license's block re-signs correctly on every `/check`.

---

## Common implementation mistakes to avoid

1. **Signing the wrong canonical string.** The signature covers `schema_version|version|keys` — NOT the raw JSON of the block, NOT the array order as entered. Sort keys, use `|`, no whitespace, then HMAC. The client recomputes exactly this; any deviation fails verification.
2. **Storing a signature in the database and re-serving it later.** `/check` re-signs every response from the row; a stale stored signature (e.g. after a future schema/version change) would fail verification and deny everything. Store content only.
3. **Forgetting to bump `permissions_version`.** Edits that don't bump are silently ignored by the client (rule 10.2). This is the #1 "I changed the permissions but the customer still has the old ones" bug.
4. **Writing `version: 0` on an edited license.** A `0` block never beats the client's own `0` full-grant backfill — the edit never applies, and worse, a full-grant `0` block reopens features that were supposedly removed.
5. **Typo'd or invented keys.** The client is deny-by-default; a key that doesn't exactly match the catalog (e.g. `setting.system` instead of `settings.system`) is a feature permanently locked for that license. The catalog must stay byte-identical in all three places (Dashboard, `check`, Flutter).
6. **Sending an invalid/unsigned block in the activation response.** Unlike `/check`, activation has no lenient fallback — a malformed or badly-signed block fails the whole activation in the client.
7. **Splitting the secret.** Deriving the HMAC key differently in the Dashboard server vs. `check`/`backup-metadata`/the client breaks every signature. All four must derive from the same literal the same way.
8. **Assuming changes are instant.** There is no polling; edits apply on the customer's next online launch (or their manual Settings > System upgrade action). Build the Dashboard's UX copy around that expectation.
9. **Letting the browser see the secret.** Signing must happen server-side only; the entitlement picker is UI, the signing is backend.
10. **Touching trial or legacy rows unnecessarily.** Trials are full-open, server-issued, and have no entitlement editor. Legacy rows must stay fully open by default; don't force or silently revoke them.
