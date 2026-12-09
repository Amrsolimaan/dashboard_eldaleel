# Server Entitlement Implementation Plan — License Entitlement Control

> **Purpose:** review-only analysis and plan for the **remaining server-side work** needed to make the deployed Supabase Edge Functions fully compatible with the completed Flutter client and the completed, approved Dashboard.
>
> **Scope constraint:** the Flutter client and the Dashboard are treated as finished, approved clients that the server must support. No review, redesign, or modification of either is in scope. **No code is written in this task.**
>
> **Reference contract:** `result_updata_admin.md` (source of truth), plus the repository files that implement it on the server side:
> - `supabase/functions/check/index.ts` — the updated `/check` (present in the repo).
> - `supabase/migrations/0003_license_permissions.sql` — the schema delta (draft, present in the repo).
> - `supabase/README.md` — deployment conventions + the documented `/activate` requirements.
> - `planDev-licensing.md` — the documented logical shape of `/activate` (no source in the repo).
> - Flutter contract files: `entitlement_keys.dart`, `license_permissions.dart`, `license_api_service.dart`, `license_models.dart`, `licensing_cubit.dart`.

---

## 1. Verified facts

### 1.1 Source availability

| Component | In this repo? | Status |
|---|---|---|
| `supabase/functions/check/index.ts` | ✅ Yes | **Present and already entitlement-aware** (see 1.2). Deployed state **unverified** (U2). |
| `supabase/migrations/0003_license_permissions.sql` | ✅ Yes | Draft migration, present. Applied state on the live project **unverified** (U1). |
| `supabase/migrations/0001_backup_metadata.sql` / `0002_license_trials.sql` | ✅ Yes | Earlier drafts; applied state unverified (U1). |
| `supabase/functions/backup-metadata/index.ts` | ✅ Yes | Unrelated to entitlement; shares the HMAC secret only. No changes required. |
| `supabase/functions/activate` | ❌ No | **Deployed server-side only.** No local source anywhere in `D:\works\RestaurantPOS`. Logical shape documented in `planDev-licensing.md` (verify-signature → key_hash lookup → status checks → store → insert `activation_history`, 5-attempt auto-REVOKE). Whether the entitlement changes exist in the deployed copy: **unverifiable from this workspace** (U4). |
| `supabase/functions/generate_key` | ❌ No | **Deployed server-side only.** No source and **no documentation** of it anywhere in the repo. Presumed role: generate a 16-char key and create the `licenses` row (`key_hash`, status `UNUSED`). Whether it needs changes: **unknown, presumed none** (U5). |
| Shared helper module | ❌ No | There is **no shared helper module**. `getAppSecret()`, `hmacSha256Hex()`, `canonicalPermissions()`, `constantTimeEquals()` are duplicated inside `check/index.ts` and `backup-metadata/index.ts`. `/activate` must duplicate the same block. |

### 1.2 What the repo's `/check` already implements (verified by reading `check/index.ts`)

- Returns a **server-side signed `permissions` block** + `permissions_updated_at` on every `ACTIVATED` and `TRIAL_ACTIVE` response.
- Canonical form: `schema_version=<v>|version=<n>|keys=<sorted,comma,list>`; signature = `hex(HMAC_SHA256(canonical, secret))` where `secret = hex(SHA256("ElD4al33lP0S")).substring(0,32)` — identical derivation to the Flutter client and `backup-metadata`.
- **Legacy backfill:** a row with NULL `permissions` / non-array `granted_keys` / `permissions_version === 0` is served the **full 21-key catalog** signed at `permissions_version` column value (read-time half of the "old licenses stay fully open" decision).
- **Trial:** `TRIAL_ACTIVE` serves the full catalog at `version 0`, `permissions_updated_at: null`.
- **Authoritative version:** the served `version` is the **column** `permissions_version` (re-signed each response), not the block's stored `version` field — aligns rule 10.2 on the client with what the Dashboard wrote.
- The `licenses` SELECT reads `permissions, permissions_version, permissions_updated_at` — hence the hard dependency on migration `0003` being applied **before** this function deploys.

### 1.3 What the completed clients require (from the contract)

**Flutter client (strict at activation, lenient-but-locking at check):**
- `/activate` success response MUST carry a structurally complete `permissions` block `{schema_version, version, granted_keys, signature}` + top-level `permissions_updated_at`. Any structural or signature failure → the **entire activation is treated as failed** (`SERVER_ERROR`). There is no deny-all fallback on the activation path.
- `/check` carries the same block; a signature failure degrades to **deny-everything** (license survives, no features); a structural failure surfaces as `SERVER_ERROR`.
- Rule 10.2 merge on the client: adopt server block only when `server.version > local.version`; equal/older → keep local; unknown `schema_version` → keep local. The client's own backfill is a self-signed full-grant at `version 0`.

**Dashboard (approved, H1/H2 fixed):**
- Writes `permissions` (with `schema_version`), bumps `permissions_version` monotonically on every entitlement edit, sets `permissions_updated_at = now()`.
- Sends `permissions.schema_version` + `permissions.granted_keys` in the activation request.
- Does **not** store signatures (relies on `/check` re-signing at serve time; relies on `/activate` returning a freshly signed block).

### 1.4 Database shape the server must produce/consume (`0003`)

```sql
alter table licenses
  add column if not exists permissions          jsonb,               -- {schema_version, version, granted_keys[]}
  add column if not exists permissions_version  bigint not null default 0,
  add column if not exists permissions_updated_at timestamptz;
create index if not exists idx_licenses_permissions_version on licenses (permissions_version);
```

`permissions_version` `DEFAULT 0` is the **legacy sentinel**. `licenses.status` is nullable (`UNUSED|ACTIVE|REVOKED|NULL`), `expires_at` NULL = lifetime — both pre-existing and untouched.

---

## 2. Missing implementation

1. **`/activate` entitlement support — MISSING/UNVERIFIED (the core remaining work).** Per `result_updata_admin.md` §"/activate endpoint changes" and `supabase/README.md` §3, the deployed `activate` must:
   - Accept the Dashboard's `permissions.schema_version` + `permissions.granted_keys` in the activation request.
   - Store them on the license row: `permissions = {schema_version, version, granted_keys}` (block `version` == column value), `permissions_version = 1` (fresh) or `previous + 1` (re-activation), `permissions_updated_at = now()`.
   - Return the signed block `{schema_version, version, granted_keys, signature}` + `permissions_updated_at` in the success `ActivationResponse`.
   - Fail activation (or otherwise handle) when the block is missing/malformed — see A6 and U6.
   - Preserve all existing behavior: request-signature + 5-minute timestamp verification, `INVALID_KEY`/`ALREADY_USED`/`HW_MISMATCH`/`KEY_REVOKED`/`TOO_MANY_ATTEMPTS`/`EXPIRED_REQUEST`, same-device re-activation allowance, `activation_history` inserts.
   - Since there is no shared helper module, duplicate the `getAppSecret` / `hmacSha256Hex` / `canonicalPermissions` / `constantTimeEquals` block (copy verbatim from `check/index.ts`).

2. **`/generate_key` — REVIEW ONLY, presumed no change.** Verify that issuing a key does **not** need to write entitlement data (permissions attach at activation, not at key generation — U5). If it writes into `licenses`, confirm it leaves `permissions_version = 0` / `permissions = NULL` so the legacy backfill applies until the Dashboard sets explicit permissions at activation.

3. **Deployment of `0003` and the updated `check` — UNVERIFIED.** The code exists; whether the live Supabase project (`zsifthqgcuyjoybekarg.supabase.co`) has the migration applied and the updated `check` deployed cannot be confirmed from this workspace (U1/U2). This is a go/no-go gate for the rest.

---

## 3. Required server changes

### 3.1 `/activate` (deployed function — the one real code change)

- **Request handling:** read `permissions` from the Dashboard's activation payload; extract `schema_version` and `granted_keys`.
- **Validation (defense-in-depth):** reject or explicitly default a missing/empty block per a business decision (U6). Do **not** silently ignore it — see A6.
- **Write:** on the activation UPDATE, also set the three new columns with `permissions_version = 1` (fresh) / `previous + 1` (re-activation) and `permissions_updated_at = now()`. Use the **same value** for the block's `version` and the column (A2).
- **Response:** return the signed block + `permissions_updated_at`, using the exact canonical/signing code from `check/index.ts`.
- **Do not change:** request signature verification, timestamp tolerance, key lifecycle logic, rate limiting, `activation_history`, existing error codes.

### 3.2 `/check` (in repo)

- No further changes expected — it already implements the contract. Confirmed alignment points: legacy backfill, trial full-grant, authoritative column version, signed block, `permissions_updated_at`.
- **Action:** review and deploy the repo version as-is; do not fork it.

### 3.3 `/generate_key`

- No changes expected. Verify only (see §8 U5).

### 3.4 No shared-module refactor (recommendation, optional)

Supabase Edge Functions are self-contained; the duplicated signing helpers in `check`/`backup-metadata` are deliberate and documented. Add the same copy to `activate`. A refactor into a shared module is possible but out of scope and risks touching already-approved code.

---

## 4. Database dependencies

- **`0003` must be applied before the updated `check` deploys** — the function `SELECT`s the three columns; a missing column fails the query → `SERVER_ERROR` on every check.
- **`0003` must be applied before the updated `activate` writes** — an INSERT/UPDATE referencing missing columns errors out, failing every activation.
- No new tables, no RLS changes, no grants. The `licenses` table keeps `REVOKE ALL FROM anon, authenticated` (functions use the service-role key).
- `backup_drive_folders`, `backup_records`, `license_trials`, `activation_history`: untouched.
- The `licenses` row is looked up by `key_hash` (activate) and `hw_fingerprint` (check) — unchanged.

---

## 5. Deployment order

```
1. Review + apply supabase/migrations/0003_license_permissions.sql   (SQL Editor / supabase db push)
2. Update + deploy supabase/functions/activate                        (the missing implementation)
3. Deploy supabase/functions/check (the repo version)                 (after 0003)
4. Deploy supabase/functions/generate_key (only if any change is found necessary)
5. Deploy backup-metadata (only if the secret handling is changed — otherwise untouched)
```

Ordering constraints:
- `0003` strictly before `check` and `activate` deploys.
- `activate` before any **new** customer activation via the Dashboard (an old `activate` silently ignores the entitlement — A6).
- The Flutter client needs **no redeploy** (already shipped and backward/forward tolerant: old clients ignore the new response fields; new clients require them, so the server must be updated before new-client activations go live).
- The Dashboard needs no co-deployment beyond its own already-approved release — but it only "works" against the server once `activate` accepts its payload.

---

## 6. Risks

| # | Risk | Severity | Mitigation / required behavior |
|---|---|---|---|
| R1 | **`activate` ignores the entitlement block** (lenient body parsing) → Dashboard believes it restricted features, license actually activates with `permissions_version = 0` → **fully open** via `/check` backfill (A6). Silent, no error anywhere. | **High** | `activate` must validate the block and either require it (reject `INVALID_REQUEST`) or apply an explicit default (U6). Never silently drop it. |
| R2 | **`permissions_version` not strictly increased** on edits → client rule 10.2 keeps its old block; edits silently never apply. | High | Dashboard (already fixed in H1/H2) must bump; server must not reset/derive. Server can optionally sanity-check monotonicity. |
| R3 | **`0003` not applied before `check`/`activate` deploy** → `SERVER_ERROR` everywhere. | High | Strict deployment order (§5). Verify via SQL Editor before function deploys. |
| R4 | **Signing-secret divergence in `activate`** (different literal/env-var secret) → every activation fails client-side signature verification (R4 in `plan_control.md` §14.1/§14-4). | High | Copy `getAppSecret()` verbatim from `check/index.ts`; confirm the deployed functions use the same derivation (explicit check in `supabase/README.md` §"Other items to double-check", item 1). |
| R5 | **Block `version` ≠ column `permissions_version`** → client sees one version at activation, another at next check; rule 10.2 masks the downgrade but the two disagree and later edits behave confusingly. | Medium | `activate` writes the same value to both (A2). |
| R6 | **Explicit keys stored with `permissions_version = 0`** → `/check` serves the **full catalog** (its legacy branch keys on the column value, not the stored keys). Mostly masked client-side by rule 10.2 (equal version keeps local), but contractually wrong and dangerous if the local file is ever lost/re-activated. | Medium | `activate` must set `permissions_version ≥ 1` for any explicit permission set. |
| R7 | **New keys with no explicit permissions** → fully open by design (legacy backfill). | Medium (business) | Confirm this is intended for keys activated without a Dashboard entitlement choice (U6). "Deny-by-default for new activations" only holds if the Dashboard **always** writes explicit permissions. |
| R8 | **Catalog drift** between Dashboard / `check` / Flutter (`entitlement_keys.dart`) → unknown keys never enforced; new client keys never grantable. | Medium | Keep the three catalogs byte-identical; bump `schema_version` simultaneously. |
| R9 | **Activation response malformed** (bad cast, missing `granted_keys`, wrong types) → whole activation fails on the strict client. | Medium | Follow the exact JSON shape in `result_updata_admin.md` §"JSON structure"; validate before returning. |
| R10 | **No local source for `activate`/`generate_key`** → cannot review, only plan. | Medium (process) | Obtain the deployed sources before implementing (U4). |

---

## 7. Compatibility considerations

### 7.1 With the Flutter client (already shipped)
- Activation success must include the signed block + `permissions_updated_at` or the activation is rejected (strict). This is the **highest-compatibility server requirement**.
- Block field names/types must be exactly: `schema_version` (int), `version` (int), `granted_keys` (array of string), `signature` (string); optional `updated_at`. Top-level `permissions_updated_at` (ISO-8601, may be `null`).
- `schema_version` must be the current catalog version `1`. An unknown `schema_version` is ignored at check-time (rule 10.2) but still parsed on activation — keep it `1`.
- Canonical form + secret must match the client's `LicensePermissions` exactly (verified reference: `check/index.ts`).
- Legacy rows (`version 0`) served full-catalog — matches the client's full-grant backfill; keep as-is.
- Trial rows served full-catalog at `version 0` — matches the client's trial path; no change.
- Old (pre-entitlement) clients: unaffected — they ignore the extra response fields and never send the new request fields.
- New clients against an **old** `activate`: fail (missing block) — hence the deployment dependency.

### 7.2 With the Dashboard (approved)
- `activate` must accept the Dashboard's activation payload exactly as the Dashboard sends it (U3 — wire field placement of `permissions` must be confirmed against the approved Dashboard's actual request, since `activate` has no source here and the Dashboard is external).
- `/check` already returns what the Dashboard's edits produce (column-based, re-signed). No Dashboard-facing change needed server-side.
- The Dashboard stores **no signature** and relies on `/check` + `/activate` re-signing — the server must never expect a stored signature to exist.
- The Dashboard's monotonic `permissions_version` must be honored (server must not re-derive/overwrite it on edits; only `/activate` sets it, and only on activation/re-activation).

### 7.3 With existing infrastructure
- `backup-metadata`: shares the secret; `verifyActiveLicense` reads `licenses.status`/`expires_at` only — unaffected by the new columns.
- RLS/grant model: unchanged.
- PostgREST `bigint` serialization: `permissions_version` arrives as a JSON number (handled in `check`); fine for a version counter.

---

## 8. Assumptions requiring confirmation

- **U1 — Migration applied?** Have `0001`/`0002`/`0003` actually been applied to the live Supabase project? (Only `0003` is new; confirm via SQL Editor.)
- **U2 — Deployed `/check`?** Is the repo's `check/index.ts` the currently-deployed version, or is an older (unsigned) version live? If older, it must be deployed after `0003`.
- **U3 — Dashboard→`activate` wire format.** The exact field names / placement of the entitlement in the Dashboard's activation request (e.g. `permissions: { schema_version, granted_keys }` top-level vs nested) must be confirmed against the approved Dashboard, since `activate` has no source here and the Dashboard is external.
- **U4 — `activate` / `generate_key` source access.** Neither function has local source. The implementation plan assumes the logical shape in `planDev-licensing.md`. The actual deployed sources must be retrieved before coding.
- **U5 — `generate_key` scope.** Confirmation that key generation needs **no** entitlement involvement (permissions are attached at activation, not at issue). If the Dashboard's "issue key" flow pre-selects permissions, that changes this answer.
- **U6 — New activation with no explicit permissions.** Business decision: if the Dashboard activates a license without choosing permissions, should the server (a) reject, (b) default to the full 21-key set (legacy-equivalent), or (c) default to deny-all? This determines "deny-by-default for new activations" and drives `activate` validation. Currently the effective behavior is (b) via the version-0 backfill.
- **U7 — Edit semantics.** Confirm the Dashboard bumps `permissions_version` on entitlement edits only (not on every license edit) — the server should not enforce either way.
- **U8 — Secret consistency.** Confirm the deployed `activate`/`check` derive the secret from the literal `ElD4al33lP0S` (not a separately configured env var). If they use an env var, all four consumers must share it (README already flags this).
- **U9 — Trial.** Confirm trials remain full-open with no Dashboard entitlement editing surface (contract already assumes yes).

---

## Summary

**Already implemented (in repo, ready to deploy):** `0003` migration draft; fully entitlement-aware `check` (signed blocks, legacy/trial backfill, authoritative column version). **Missing/unverified (deployed-only):** `/activate` entitlement support (the sole real code change) and `/generate_key` verification. **Hard dependencies:** `0003` before any function deploy; updated `activate` before any new activation. **Dominant risks:** silent ignore of the entitlement block by `activate` (R1), version monotonicity (R2), and signing-secret consistency (R4). **Key confirmations needed:** U1–U9, of which U1/U2/U3/U4 are blocking.
