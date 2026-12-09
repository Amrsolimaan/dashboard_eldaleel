# Entitlement Notes — Waste (الهالك) Bundling

> Waste (Phase 7) reuses the existing `inventory` entitlement key (`'inventory'`). No dedicated `'waste'` key exists in this Dashboard, in the POS client, or in `supabase/functions/check|activate` (`ALL_ENTITLEMENT_KEYS` stays 21 keys, `entitlementSchemaVersion` stays `1`).

## Packaging

- Waste cannot be sold independently of Inventory. Granting `inventory` unlocks both the "المخزون" tab (ingredients/products/stocktake/suppliers) **and** the "الهالك" tab plus its inline flows. Revoking `inventory` locks both.
- Dashboard label `lib/core/constants/entitlement_keys.dart:90` now reads `المخزون (Inventory) — يشمل الهالك` with tooltip `entitlementKeyDescriptionInventory = 'المخزون يشمل الهالك — يشاركان نفس الترخيص'` (`entitlement_picker.dart` Tooltip for `key == 'inventory'`). No 22nd toggle was added; chip count remains `n/21`.

## POS report/operation gaps (known, POS-side only)

This Dashboard change is label/UI visibility only — it does **not** make waste truly separable. The POS app still has:

- **G1:** invoice-detail waste conversion buttons (`pos/invoice_detail_screen.dart` `_WasteLineButton`/`_ConvertAllWasteButton`) are not yet entitlement-gated (`isReturn && hasWasteAvailable` only).
- **G3:** waste cards in Inventory Report (`inventory_report_tab.dart` `_WasteSection`) and Financial Center (`financial_center_tab.dart` waste P&L row + 4th KPI) live under the broader `reports` entitlement only, not `inventory`.

Both are documented in `waste_feature_dashboard_handoff.md §6`. They must be patched in the POS app before waste is marketed as an independently controllable feature. Until then, do not promise customers that disabling waste alone will hide those surfaces — the Dashboard toggle for `inventory` already controls waste’s main tab, but G1/G3 remain visible until the POS patch ships.

## Future split

Splitting to an independent `waste` key requires a coordinated release: bump `entitlementSchemaVersion` to `2`, add `'waste'` to `allEntitlementKeys` + `mainTabKeys[4]='waste'`, mirror `ALL_ENTITLEMENT_KEYS` server-side, and update the POS. Not done here.
