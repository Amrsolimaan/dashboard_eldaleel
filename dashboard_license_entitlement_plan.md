# Dashboard License Entitlement Control — Implementation Plan

> This document is the single source of truth for upgrading this repository's Dashboard so it becomes fully compatible with the already-shipped Flutter License Entitlement Control implementation.
>
> **Audience:** anyone unfamiliar with the project. Reading only this file must be enough to understand the complete architecture and the implementation plan.
>
> **Companion specification:** `result_updata_admin.md` (the source-of-truth spec generated from the final Flutter implementation). This plan does not replace it; it translates its requirements into concrete work for this repository.

---

## 1. Repository scope and context

- **This repository is ONLY the Dashboard project** (Flutter, Android). It is a developer/admin tool that manages El-Daleel POS licenses.
- The **Flutter client** (the POS app that customers run) is a *separate* repository. It is already shipped and is the source of truth for the entitlement contract.
- The **Supabase Edge Functions** (`generate_key`, `activate`, `check`) are deployed server-side. **None of their source code exists in this repository.** The only Edge Function source present here is `migrate_backups`.
- This plan never treats Flutter client files as implementation targets. They are referenced only as **external compatibility requirements** (the contract this Dashboard must satisfy).

### Current licensing workflow (as built today)

1. Admin opens the Dashboard and logs in with the embedded admin password (`AdminAuthScreen` + `AdminAuthCubit`).
2. **Generate tab** (`GenerateScreen` → `GenerateCubit` → `GenerateService.generateKey`): the admin enters optional customer data and an expiry, then the Dashboard POSTs to `…/functions/v1/generate_key` with `{customer_name, customer_email, customer_phone, expires_days, admin_secret}`. The server creates an `UNUSED` license row and returns a key + `expires_at`.
3. The customer activates that key in the Flutter app via `/activate`; the app checks in periodically via `/check`.
4. **Customers tab** (`LicensesScreen` → `LicensesCubit` → `LicensesService`): lists licenses directly from Supabase and supports revoke / reset / delete / delete-customer / view-backups. There is **no edit flow** (no expiry or customer editing) and **no entitlement concept anywhere** in the Dashboard today.

### What the new system requires of the Dashboard (summary)

Each license must carry an explicit, server-signed **entitlement set** (`granted_keys`). The Flutter app is deny-by-default: any feature whose key is absent is blocked. The Dashboard is the authority that decides which keys each license gets, and it must write that decision to the license row. The server signs and serves the block to the client.

---

## 2. Work separation (never mix these)

All work is split into two strictly separate categories. Category B is not implemented in this repository; it is performed against the deployed functions and must be tracked/deployed separately.

### A. Dashboard repository work

Everything that will be implemented inside this repository:

- Entitlement key catalog constant (the 21 keys, `schema_version = 1`).
- `LicenseModel` extension (parse the three new columns).
- Permission write/validation logic in the services layer.
- Reusable entitlement picker widget (grouped checkboxes).
- Entitlement editor dialog (license detail/edit flow).
- Generate-flow wiring (collect entitlement, submit it with the request).
- Licenses-screen wiring (state badge, edit action).
- Database migration file (applied against the live Supabase project).
- Optional unit tests for the pure entitlement helpers.

### B. External server work

Everything that must be implemented in the deployed Supabase Edge Functions because their source is not in this repository:

- **`generate_key`** — accept the entitlement block, store it on the new license row, return `license_id`.
- **`activate`** — read the stored block, sign it, return the signed block + `permissions_updated_at`.
- **`check`** — already updated in the Flutter repository; verify the deployed version matches.
- **`backup-metadata`** — unchanged, but re-verify it derives the same HMAC secret.

Category A and B changes are **never mixed** in the same file or same task. Category A is the only code authored here. Category B is delivered as documented contracts (request/response shapes, signing rules) plus deployment steps.

---

## 3. HMAC signing is NEVER implemented inside this Dashboard

- The Dashboard is a **Flutter client**. It holds the Supabase anon key and the existing admin password — it is not a trusted server.
- The entitlement signing secret is `hex(SHA256("ElD4al33lP0S"))` truncated to its first 32 hex characters. It must remain **server-side only** and must never be compiled into, or sent to, this application or any browser/non-server code path.
- Therefore the Dashboard **never computes, verifies, or embeds a signature**.
- The Dashboard's only responsibility with respect to signatures is to **prepare and submit permission data** (the content: `schema_version`, `granted_keys`, and the version) and to ensure the **server signs responses** (`activate` signs the activation response; `check` re-signs at serve time).
- The signing rules (`canonicalPermissions()`: `schema_version=<v>|version=<n>|keys=<sorted keys joined by ','>`, `hmacSha256Hex()`, lowercase hex output, key derivation identical across `activate`/`check`/`backup-metadata`) are documented here only as an **external contract for Category B**. They must be copied verbatim from the `check` function's `signPermissionsBlock()` in the Flutter repository.

---

## 4. The three new database columns and `permissions_version`

The live Supabase project's `licenses` table must gain three columns (spec `supabase/migrations/0003_license_permissions.sql`):

```sql
alter table licenses
  add column if not exists permissions          jsonb,
  add column if not exists permissions_version  bigint not null default 0,
  add column if not exists permissions_updated_at timestamptz;

create index if not exists idx_licenses_permissions_version
  on licenses (permissions_version);
```

- `permissions` — JSONB `{ "schema_version": 1, "version": N, "granted_keys": ["pos", …] }`.
- `permissions_version` — `NOT NULL DEFAULT 0`. **`0` is the legacy sentinel**: a row at `0` (or with NULL `permissions`) predates the permission system and is treated as "fully open" by the client.
- `permissions_updated_at` — `timestamptz`, NULL for legacy rows.

### Version-bump rules (recommended single-writer discipline — requires confirmation)

The component that actually writes `permissions_version` **cannot be verified from this repository**: the source of `generate_key` and `activate` is external. The following separates the verified lifecycle from the recommended ownership model, which must be confirmed during Category B implementation.

Lifecycle (external requirement from `result_updata_admin.md`):

- Start value `0` (legacy). Fresh issuance with an explicit block → `1`. Every entitlement edit → `previous + 1`. Never re-used, never reset, never `0` for an explicit/edited license (a `0` block would never beat the client's own `0` full-grant backfill, so the edit would silently never apply).
- The client (rule 10.2 / no-downgrade) adopts a server block only when `server.version > local.version`. Missing a bump is the #1 "I changed the permissions but the customer still has the old ones" bug.

Ownership (architectural recommendation):

- **Current recommendation:** to avoid version double-bumps, only one component should own `permissions_version` writes. Our recommended architecture is for the Dashboard to write the version exactly once per entitlement change (edits), and for `generate_key` to write it once at issuance (Flow A) — while `activate` only reads and signs. In Flow B the Dashboard writes it at issuance instead.
- **However, this must be confirmed when implementing the server-side functions**, because their source code is outside this repository. If the deployed `activate` already writes or bumps the version, the Dashboard-side write logic must be reconciled so that only one component ever writes it.

### Double-version-bump risk (guardrail — recommended, requires confirmation)

If `activate` also incremented `permissions_version`, a fresh license issued by the Dashboard at version `1` would be bumped to `2` on the client's very first activation — an unintended, spurious version that the client would adopt as "newer" with identical content. That breaks the monotonic version's meaning, pollutes the audit trail, and can confuse future diffing.

**Current recommendation:** to avoid version double-bumps, only one component should own `permissions_version` writes. Our recommended architecture is for the Dashboard (or `generate_key` during issuance) to write the version exactly once per entitlement change, while `activate` only reads and signs:

1. `permissions_version` is written **exactly once** when permissions change — by the Dashboard (edits) and, at issuance, by `generate_key` (Flow A) or the Dashboard (Flow B).
2. **`activate` should only READ and SIGN the stored block** — it should not increment the version, rewrite the columns, or touch `permissions_updated_at`.
3. `check` also only reads, re-signs, and serves.

**However, this must be confirmed when implementing the server-side functions**, because their source code is outside this repository. If the deployed `activate` already owns version writes, the Dashboard must not also write it (or the two flows must be reconciled) so the version stays a single, reliable ordering signal. Why this matters beyond correctness: the version is the client's only signal that a block is new — if two writers touch it, edits can be silently lost or mis-ordered.

---

## 5. Data flow after the upgrade

1. **Issuance (activation time).** The Dashboard collects the entitlement selection, computes the block (`version = 1` for a fresh license), and persists it to the new license row (see §6 for the two storage flows). When the customer activates, `activate` reads the stored block, signs it, and returns it; the client enforces it immediately. A malformed or badly-signed activation block fails the whole activation client-side, so the block must be structurally complete and correctly signed on the very first response.
2. **Edits.** The Dashboard edits the entitlement, bumps `permissions_version` (`previous + 1`), and updates `permissions_updated_at`. Edits apply on the customer's next online `/check` (startup only — there is no polling) or their manual Settings > System upgrade action.
3. **Every online `/check`.** The already-updated `check` function re-signs the stored block from the row and serves it; the client applies the no-downgrade rule and persists.
4. **Legacy rows** (`version = 0` / NULL) are served the full catalog at version `0` by `check` and stay fully open until the first explicit Dashboard edit.

> Note: the flow above assumes the **recommended** single-writer model (§4) — the Dashboard writes the version at issuance/edits while `activate` only signs. The actual writer of `permissions_version` is confirmed during Category B implementation; if the deployed functions differ, this flow is adjusted accordingly rather than assumed.

---

## 6. Issuance storage — two documented flows

The Dashboard issues a license by calling `generate_key`. Today that function does not store entitlement and does not return the row id. The issuance must end with the entitlement columns written to the new row. Two flows achieve this; the Dashboard code supports both. **Both are architectural recommendations** — which one the deployed `generate_key` actually supports must be confirmed (see §16).

### Flow A (preferred): `generate_key` stores the entitlement

- The Dashboard sends `permissions: { "schema_version": 1, "granted_keys": [...] }` inside the `generate_key` request (validated, de-duplicated, sorted).
- The updated `generate_key` (Category B) validates the keys against the catalog, stores `permissions` / `permissions_version = 1` / `permissions_updated_at = now()` on the new row in the same operation, and returns `license_id`.
- Atomic, no write ordering concern. **This is the recommended contract; whether the deployed function can accept and store the entitlement must be confirmed.**

### Flow B (fallback): `generate_key` returns `license_id`, Dashboard writes directly

- If `generate_key` cannot store permissions immediately, it must **at least return `license_id`**.
- The Dashboard then writes the entitlement columns directly through `LicensesService` (the same direct-Supabase write path already used for revoke/reset/delete), computing `version = 1` for a fresh row.
- Slightly less atomic (two writes: create row, then update columns) but fully supported and requires no signing on the Dashboard side.

Both flows produce an identical end state: the new license row carries the entitlement block with `permissions_version = 1`. The Dashboard's `updatePermissions` service method exists regardless, because the edit flow needs it anyway.

---

## 7. Permission catalog (the contract, byte-identical)

`schema_version = 1`. The 21 keys below must be **byte-identical** to the Flutter client's `entitlement_keys.dart` and to `check/index.ts` `ALL_ENTITLEMENT_KEYS`. A typo or invented key is a feature permanently locked for every new license (the client is deny-by-default).

| Key | Feature | Group |
|---|---|---|
| `pos` | نقطة البيع (POS) | Main pages |
| `products` | الأصناف (Products) | Main pages |
| `inventory` | المخزون (Inventory) | Main pages |
| `suppliers` | الموردون (Suppliers) | Main pages |
| `shifts` | الورديات (Shifts) | Main pages |
| `employees` | الموظفون (Employees) | Main pages |
| `payroll` | الرواتب (Payroll) | Main pages |
| `customers` | العملاء (Customers) | Main pages |
| `offers` | العروض (Offers) | Main pages |
| `reports` | التقارير (Reports) — parent | Main pages |
| `settings` | الإعدادات (Settings) — parent | Main pages |
| `settings.restaurant` | 🏪 معلومات المنشأة | Settings sub-tabs |
| `settings.employees` | 👥 الموظفون | Settings sub-tabs |
| `settings.financial` | 🏦 المالية | Settings sub-tabs |
| `settings.permissions` | 🔐 الصلاحيات | Settings sub-tabs |
| `settings.system` | ⚙️ النظام | Settings sub-tabs |
| `settings.inventory` | 📦 المخزون | Settings sub-tabs |
| `settings.suppliers` | 🚚 الموردون | Settings sub-tabs |
| `settings.fingerprint` | 👆 البصمة | Settings sub-tabs |
| `reports.employee` | تقارير الموظفين | Reports sub-tabs |
| `reports.expenses` | تقارير المصروفات | Reports sub-tabs |

Business rules implemented in the Dashboard UI:

- **Deny-by-default is explicit in the UI:** everything unchecked = everything blocked. The default is all 21 checked (the "fully open" equivalent of a legacy license).
- **Hierarchy awareness (warn, not block):** granting a `settings.*` / `reports.*` child without its parent yields nothing reachable (the client hides the whole parent tab without the parent key). Show a warning.
- **No GM concept:** the entitlement layer has no admin escape hatch; the Dashboard must not model one.
- **Stored blocks are sorted and de-duplicated** for diff-ability and audit consistency.

Dashboard-side validation rules before writing any block:

1. Every key must be in the catalog (unknown keys → reject/flag).
2. `schema_version` must be `1`.
3. `version` must be `previous + 1` (fresh: `1`); never lower/equal, never `0`.
4. De-duplicate before sorting/signing content.
5. Parent/child consistency → warning only.
6. Sorting determinism: always store sorted.

---

## 8. JSON the Dashboard generates / the server returns

**Stored `permissions` JSONB** (written by the Dashboard; the `version` field must equal the `permissions_version` column):

```jsonc
{
  "schema_version": 1,
  "version": 7,
  "granted_keys": ["pos", "products", "inventory", "settings", "settings.system"]
}
```

**Signed block on the wire** (returned by `activate`/`check`, parsed by the client): the same object **plus** `signature` (lowercase-hex HMAC-SHA256), and optionally `updated_at`. The server serves the timestamp separately as a top-level `permissions_updated_at` (ISO-8601 UTC with `Z`; NULL for legacy). The Dashboard never produces the signature — the server does.

---

## 9. Existing code that will be reused

Nothing existing is rewritten. The following are **extended only**:

- `lib/features/generate/presentation/screens/generate_screen.dart` — extended with the entitlement picker section and key-passing.
- `lib/features/generate/presentation/cubit/generate_cubit.dart` — extended to thread `grantedKeys` into the request.
- `lib/features/generate/presentation/cubit/generate_state.dart` — extended to carry the optional `licenseId`.
- `lib/features/generate/data/generate_service.dart` — extended to accept and submit the entitlement block and parse `license_id`.
- `lib/features/licenses/presentation/screens/licenses_screen.dart` — extended with an entitlement-state badge, a "تعديل الصلاحيات" menu action, and the editor dialog hookup.
- `lib/features/licenses/presentation/cubit/licenses_cubit.dart` — extended with `editPermissions(...)` (mirrors the existing `revoke`/`reset`/`delete` pattern).
- `lib/features/licenses/presentation/cubit/licenses_state.dart` — unchanged (no state shape change required).
- `lib/features/licenses/data/licenses_service.dart` — extended with `updatePermissions(...)` and `makePermissionsExplicit(...)`, reusing the existing direct-Supabase write pattern.
- `lib/core/models/license_model.dart` — extended with three new parsed fields and computed getters.
- `lib/core/constants/api_constants.dart` — unchanged (same `generate_key` URL, same Supabase project).
- `lib/main.dart`, `lib/features/home/home_screen.dart`, `lib/features/auth/*` — unchanged.
- `lib/features/backups/*`, `lib/features/migration/*`, `supabase/functions/migrate_backups/*`, migrations `001–003` — unchanged.
- `pubspec.yaml` — unchanged; no new dependencies needed (`http`, `supabase_flutter` are already present).

---

## 10. Files that will be created

| File | Purpose |
|---|---|
| `lib/core/constants/entitlement_keys.dart` | The 21-key catalog + `schemaVersion = 1`, Arabic labels, grouping metadata, and pure helpers: `validateKeys`, `dedupeAndSort`, `computeNextVersion`, `buildPermissionsBlock`, `isLegacyPermissions`, `hasUnreachableChildren`. No I/O — unit-testable. |
| `lib/features/licenses/presentation/widgets/entitlement_picker.dart` | Reusable grouped picker (main pages / settings sub-tabs / reports sub-tabs), select-all/none, deny-by-default copy, parent/child warning. Used by both the Generate tab and the editor dialog. |
| `lib/features/licenses/presentation/widgets/entitlement_editor_dialog.dart` | Dialog for editing a license's entitlement: pre-filled picker, current→next version display, legacy first-edit "point of no return" warning, and "applies on next online check" copy. |
| `supabase/migrations/004_add_license_permissions_columns.sql` | The three-column migration (same SQL as the spec's `0003`), renumbered for this repo's convention, applied to the live project. |
| `test/entitlement_helpers_test.dart` (optional, recommended) | Unit tests for the pure entitlement helpers (catalog validity, dedupe/sort, next-version, block shape, legacy detection). |

---

## 11. Files that will be modified

| File | Change |
|---|---|
| `lib/core/models/license_model.dart` | Add `permissions` (`Map<String, dynamic>?`), `permissionsVersion` (`int`, default 0), `permissionsUpdatedAt` (`DateTime?`); parse them in `fromJson`; add getters `grantedKeys`, `isLegacyPermissions`, `hasExplicitPermissions`. |
| `lib/features/licenses/data/licenses_service.dart` | Add `updatePermissions({licenseId, grantedKeys})` (validate → next version → write three columns) and `makePermissionsExplicit(licenseId)` (full 21-key block at version 1). |
| `lib/features/generate/data/generate_service.dart` | Accept `grantedKeys`; add `permissions: {schema_version, granted_keys}` to the request payload; parse optional `license_id` into the result. |
| `lib/features/generate/presentation/cubit/generate_cubit.dart` | Accept and forward `grantedKeys` to the service; keep the existing result contract. |
| `lib/features/generate/presentation/cubit/generate_state.dart` | Add optional `licenseId` to `GenerateSuccess`. |
| `lib/features/generate/presentation/screens/generate_screen.dart` | Insert the entitlement picker section between "مدة الصلاحية" and the generate button; pass the selected keys on submit. |
| `lib/features/licenses/presentation/screens/licenses_screen.dart` | Add the entitlement-state badge on license rows; add the "تعديل الصلاحيات" popup action opening the editor dialog. |
| `lib/features/licenses/presentation/cubit/licenses_cubit.dart` | Add `editPermissions(licenseId, grantedKeys)` → service call → `load()` refresh. |

---

## 12. Implementation order (with reasons)

1. **Database migration** — add `004_add_license_permissions_columns.sql` and apply it to the live project. Comes first because every other step (service writes, function deploys) depends on the columns existing; functions fail on a missing column.
2. **Catalog constant (`entitlement_keys.dart`) + `LicenseModel` fields** — pure, low-risk, no UI impact. Everything else imports the catalog and the model, so they must exist first.
3. **Service layer** (`LicensesService.updatePermissions` / `makePermissionsExplicit`) — depends on steps 1–2; provides the single write path both the edit flow and the issuance fallback use.
4. **Reusable picker widget** — depends on the catalog; a pure UI building block needed by both flows, so it is built once before either screen uses it.
5. **Generate flow wiring** (service → cubit → state → screen picker) — depends on steps 2–4; delivers issuance-time entitlement collection.
6. **Licenses screen + cubit** (badge, editor dialog, edit action) — depends on steps 1–4; delivers the edit flow and legacy display.
7. **Unit tests for the pure helpers** (optional) — after the logic exists, to lock the validation/version rules.
8. **Deployment of Category B server work** (see §13) — after the Dashboard code is ready, so the contracts it sends are honored.
9. **End-to-end verification** — new restricted license → client shows only granted features; edit → next online check/upgrade applies it; legacy license stays fully open; every `/check` re-signs correctly.

Each step is a prerequisite for the next: catalog/model before services before UI; DB before anything that writes columns; server functions before any real end-to-end test.

---

## 13. Deployment order (Category B — external server work)

```
Database migration (004 / 0003 columns)
        ↓
check deployment
        ↓
activate deployment
        ↓
generate_key deployment
        ↓
Dashboard deployment
```

Why this order is important:

- **Database migration first.** Both `check` and `activate` `SELECT` the three new columns; deploying them before the migration causes query failures.
- **`check` before `activate`.** `check` is the always-online, startup path and the reference implementation for the signing helper shape (`canonicalPermissions` + `hmacSha256Hex` + `getAppSecret`). Deploying it first means the "already-updated" server behavior the client relies on every launch is live before anything else changes.
- **`activate` next.** Activation is the critical, strictest path — a malformed/badly-signed block fails the entire activation client-side. It must be live before any new restricted license is handed to a customer.
- **`generate_key` after.** Issuance produces new rows; it should only store entitlement once `activate` can correctly sign what issuance stores. (Under Flow A it stores the entitlement; under Flow B it only returns `license_id`. Either way the ordering is unchanged.)
- **Dashboard last.** Only after the server accepts, stores, signs, and serves the new contract should the Dashboard start submitting entitlement data; otherwise issuance would send blocks the server ignores or mishandles.
- `backup-metadata` is unchanged but must be re-verified to derive the identical HMAC key (it shares the secret).

---

## 14. External server contracts (Category B — not implemented here)

### `generate_key` (updated — recommended contract, requires confirmation)

- **Request:** existing fields plus `permissions: { "schema_version": 1, "granted_keys": [...] }`.
- **Recommended behavior:** validate keys against the catalog; store `permissions` (block `version` == column), `permissions_version = 1` for a fresh issuance, `permissions_updated_at = now()`; return `license_id`. (Fallback contract: return at least `license_id`; the Dashboard then writes the columns directly — see §6 Flow B.)
- Existing failure modes and `activation_history` / `backup_drive_folders` behavior unchanged.
- Whether the deployed function can actually store the entitlement (Flow A) or only return `license_id` (Flow B) must be confirmed before issuance is relied upon.

### `activate` (updated — recommended behavior, requires confirmation)

- **Recommended behavior:** on a row with a stored block, **read it, sign it, return it** — `permissions: {schema_version, version, granted_keys, signature}` + `permissions_updated_at`. **Recommended: never increments `permissions_version` and never rewrites the columns** (see §4 double-bump guardrail). On a legacy row (no block), serve the full catalog / legacy semantics unchanged. The deployed function's actual behavior must be confirmed during Category B implementation.
- **Signing:** copy `signPermissionsBlock()` from `check/index.ts` verbatim (canonical string `schema_version=<v>|version=<n>|keys=<sorted, comma-joined>`, secret = `hex(SHA256("ElD4al33lP0S")).substring(0,32)`, HMAC-SHA256 over UTF-8, lowercase hex output).
- **Critical:** never return a block with a missing `granted_keys` or a bad signature — the client rejects the whole activation.

### `check` (verify only)

- Already updated in the Flutter repository; confirm the deployed version re-signs the stored block at serve time and serves legacy rows the full catalog at column version 0.

---

## 15. Risks and Open Decisions

- **RLS policy verification.** The Dashboard writes the new columns via the anon key (the same path it uses for revoke/reset/delete today). If the `licenses` UPDATE policy is column-restricted, it must be extended to allow updating `permissions` / `permissions_version` / `permissions_updated_at`. Verify during the DB step before trusting the write path.
- **`generate_key` deployment dependency.** Its source is not in this repo and its current behavior is unknowable from here. The plan's Flow A depends on it being updated; Flow B (return `license_id`) is the fallback. Confirm which flow the deployed function will support before relying on issuance-time storage.
- **Catalog synchronization.** The 21 keys must stay byte-identical across this Dashboard, `check/index.ts`, and the Flutter client. Any divergence permanently locks or opens features for new licenses. Diff against both before release; bump `schema_version` only when the key set itself changes (and then simultaneously in all three places).
- **Legacy licenses.** Rows at `permissions_version = 0` / NULL must be displayed as "fully open", never force-migrated, never silently revoked. The optional "make explicit" action (full 21-key block at version 1) is safe; the first real entitlement edit is the point of no return and must be confirmed in the UI.
- **Trial compatibility.** Trials are server-issued via `license_trials` (keyed by `hw_fingerprint`, not a `licenses` row) and carry no entitlement editor. This Dashboard only reads the `licenses` table, so no trial rows can appear in the editor and no activation flow here can inject permissions into a trial. No work required — confirmed as a no-op.
- **Version-bump rules.** Recommended: the Dashboard is the single writer of `permissions_version` (`previous + 1`, fresh = 1, never 0, never reused), and `activate`/`check` only read and sign. This is an **assumption requiring confirmation** (see §16) — if the deployed `activate` already writes the version, the Dashboard logic must be reconciled to avoid the double-bump risk described in §4.
- **No polling behavior.** There is no live polling; entitlement edits apply on the customer's next online launch or their manual Settings > System upgrade action. The Dashboard's UX copy must set that expectation (no "applied instantly" claims).
- **Open decision (pending approval).** Issuance storage: Flow A (`generate_key` stores entitlement, recommended) vs Flow B (`generate_key` returns `license_id`, Dashboard writes directly). The Dashboard code supports both; the choice depends on whether the deployed `generate_key` can be updated.

---

## 16. Assumptions & Decisions Requiring Confirmation

This section separates what is actually known from what is recommended or unverified. **Nothing in the "recommendations" or "assumptions" categories should be treated as an established fact.**

### Verified facts (confirmed from this repository)

- This repository is the Dashboard only: a Flutter (Android) client app. The only Edge Function source present is `supabase/functions/migrate_backups/index.ts`.
- The generate flow calls `generate_key` with `{customer_name, customer_email, customer_phone, expires_days, admin_secret}` and currently sends **no entitlement**; the response parsed by the Dashboard is `key` + `expires_at` (no `license_id`).
- The `licenses` table currently has no `permissions` / `permissions_version` / `permissions_updated_at` columns, and no migration or model field for them exists in this repo.
- `LicensesService` already reads and writes the `licenses` table directly via the anon-key Supabase client (revoke / reset / delete). This is the pattern the entitlement writes will reuse.
- No entitlement, permissions, granted-key, or signature code exists anywhere in this repo (verified by search).
- The Dashboard currently has no license edit flow (no expiry/customer editing) — the entitlement editor is net-new UI, not an extension of an existing edit form.

### External requirements (from `result_updata_admin.md` — the client contract)

- The 21-key catalog and `schema_version = 1` must be byte-identical to the Flutter client and to `check`.
- Activation responses must carry a signed `permissions` block plus top-level `permissions_updated_at`; a malformed or badly-signed block fails the entire activation client-side (no lenient fallback).
- `/check` serves/re-signs the stored block; legacy rows (`permissions_version = 0` / NULL) are served the full catalog at version `0` and stay fully open.
- Version lifecycle: `0` = legacy, fresh = `1`, every entitlement edit = `previous + 1`, never `0` for an explicit/edited license.
- Client no-downgrade (rule 10.2): the client adopts a server block only when `server.version > local.version`; equal/older or unknown `schema_version` keeps the local block.
- Signing secret (`hex(SHA256("ElD4al33lP0S"))` truncated to 32 hex chars), canonical string, and HMAC rules are a Category B contract only.

### Architectural recommendations

- **Single writer for `permissions_version`:** the Dashboard (edits) and `generate_key` at issuance (Flow A) — or the Dashboard at issuance (Flow B) — write the version exactly once per change; `activate`/`check` only read and sign. Chosen to avoid the double-bump risk (§4).
- **Issuance storage, Flow A (preferred):** `generate_key` accepts and stores the entitlement; **Flow B (fallback):** `generate_key` returns `license_id` and the Dashboard writes the columns directly. The Dashboard code supports both.
- **Signing is never implemented in the Dashboard.** The server signs responses.
- **Deployment order:** migration → `check` → `activate` → `generate_key` → Dashboard (§13).

### Assumptions that require confirmation

- **Who finally owns `permissions_version` writes** — the Dashboard, `generate_key`, or `activate`. The deployed function source is external, so this cannot be verified from this repository.
- **Whether `generate_key` will store the entitlement directly** (Flow A), or **return `license_id` only** (Flow B), or neither. Affects which issuance path is active.
- **RLS policy assumptions:** the anon-key client already UPDATEs `licenses` (revoke/reset/delete), which implies an UPDATE policy exists — but whether that policy permits writing the three *new* columns (e.g. no column-level restriction) is unverified. Must be checked when the migration is applied.
- **Deployed Edge Function behavior:** the actual current behavior of `generate_key`, `activate`, and `check` (whether they already write columns, sign correctly, and match the updated contracts) is unknowable from this repo and must be confirmed against the deployed code.
- **`generate_key` response extension:** whether adding `license_id` to its response breaks any existing consumer is unverified.
- **`backup-metadata` secret derivation:** assumed to share the identical HMAC key; must be re-verified, since a mismatch breaks signature verification everywhere.
- **No polling behavior:** the spec states edits apply on the next online check / manual upgrade; this drives the Dashboard's UX copy and should be confirmed against the actual client if precision matters.

---
# Out of Scope

The following are intentionally NOT part of this implementation:

- No changes to the Flutter client repository.
- No changes to client-side entitlement enforcement.
- No implementation of HMAC signing inside this Dashboard.
- No redesign of existing Dashboard architecture.
- No modifications to backup features.
- No changes to authentication flow.
- No changes unrelated to License Entitlement Control.
- No automatic schema evolution beyond schema_version = 1.
---------

# Definition of Done

The implementation is considered complete only when all of the following are true:

- Database migration is created.
- All new Dashboard UI is implemented.
- Existing UI behavior remains unchanged except where documented.
- Generate flow submits entitlement data.
- License edit flow updates permissions correctly.
- Validation rules are implemented.
- Legacy licenses remain compatible.
- No HMAC code exists in this repository.
- flutter analyze completes without errors.
- Existing functionality is not regressed.
- Every implemented requirement can be traced back to this document or result_updata_admin.md.

---------
*End of document. Implementation starts only after this plan is approved.*
