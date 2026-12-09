# Supabase — this project owns neither schema nor Edge Function source

Retired by `plan_online_migration.md` **P1** (2026-09-13), confirming **C-7** (migrations) and **D-8** (Edge Function source): the POS project (`D:\works\RestaurantPOS\flutter\restaurant_pos\supabase\`) is the single canonical source of truth for both, regardless of which app calls a given function.

- **`migrations/`** — retired, now empty. The reconciled series lives at `D:\works\RestaurantPOS\flutter\restaurant_pos\supabase\migrations\` (`0001`–`0010`, superseding this project's former `001`–`004` and the POS project's own former `0001`–`0005`). See `plan_online_migration.md` P1 for the full reconciliation writeup, including **C-16** (a genuine schema conflict P1 found and flagged, not silently resolved).
- **`functions/`** — retired. `activate/` was byte-identical to the POS copy and is deleted here; `migrate_backups/` has moved to `D:\works\RestaurantPOS\flutter\restaurant_pos\supabase\functions\migrate_backups\` unchanged (its deployment README moved with it).

**This project remains an HTTP caller only** — it calls `generate_key` (and, before this move, `activate` and `migrate_backups`) over HTTPS against the live Supabase project, the same way it always has. Nothing about how the Dashboard *calls* these functions changes; only where their *source* lives changed.

Per **C-11**, none of these functions were modified or redeployed as part of this move — it is pure file relocation.
