# M4 API Migration Final Report — Suppliers & Purchases

Date: 2026-12-17
Scope: `mobile_app` only. React and backend services were not modified.
Analysis: `M4_API_MIGRATION_ANALYSIS.md`.

## 1. Supplier integration status

**PASS** for every operation the backend supports:
- Listing (`GET /suppliers/shop/{shop_id}`), details (`GET /suppliers/{id}?shop_id=`), creation (`POST /suppliers` with `X-Idempotency-Key`), partial update (`PATCH /suppliers/{id}?shop_id=`).
- Search/filtering/pagination in the Flutter repository: shop list with `limit/offset`, client-side search, type, city, state, outstanding/cleared (outstanding derived from real purchases), date range.
- Supplier purchase history/stats derived from `GET /purchases/shop/{shop_id}` (count, purchased amount, paid amount, outstanding).
- Outstanding balances and transactions via the Purchase Service (`/purchases/payments/supplier/{id}`, `/purchases/{id}/clear-outstanding`).
- Custom fields via `inventq-utility-service` (`entity_type=supplier`): list definitions, create definition, read/write values.

Unsupported and explicit (no HTTP call): supplier delete and bulk delete (501, deactivate via `PATCH is_active:false` instead); custom-field edit/delete (501); direct balance edits (501).

## 2. Purchase integration status

**PASS** for:
- Listing (`GET /purchases/shop/{shop_id}`), details (`GET /purchases/{id}?shop_id=`), creation (`POST /purchases`), edit (`PATCH /purchases/{id}?shop_id=`), cancel (`POST /purchases/{id}/cancel`), payment (`POST /purchases/{id}/clear-outstanding`), return (`POST /purchases/{id}/return`).
- Items, supplier selection, product selection, pricing, GST (`INCLUSIVE/EXCLUSIVE`), charges (`UNIT/VALUE/QTY/EQUAL`), discounts, totals, history, search/filtering, pagination (`limit/offset` fetched then filtered client-side).

Unsupported and explicit (501): Purchase Orders, goods receipt against a PO, production entries; purchase custom fields (the utility service has no `purchase` entity type). Draft deletion removes local drafts only; saved purchases must be cancelled.

## 3. Endpoint mapping

| Flutter method | Endpoint |
|---|---|
| `getSuppliers` | `GET /suppliers/shop/{shop_id}` + `GET /purchases/shop/{shop_id}` (stats) |
| `getSupplierById` | `GET /suppliers/{id}?shop_id=` + purchases stats + `GET /custom-fields/values/supplier/{id}` |
| `createSupplier` | `POST /suppliers` |
| `updateSupplier` | `PATCH /suppliers/{id}?shop_id=` |
| `bulkImportSuppliers` | repeated `POST /suppliers` |
| `updateOutstanding` | `POST /purchases/{purchase_id}/clear-outstanding?shop_id=` |
| `getSupplierLedger` | `GET /purchases/payments/supplier/{id}?shop_id=` |
| `getCustomFieldDefinitions` / `upsert...` / values | `/custom-fields/definitions`, `/custom-fields/values` |
| `getPurchases` | `GET /purchases/shop/{shop_id}` |
| `getPurchaseById` | `GET /purchases/{id}?shop_id=` |
| `createDirectPurchase` | `POST /purchases` |
| `updateDirectPurchase` | `PATCH /purchases/{id}?shop_id=` |
| `cancelPurchase` | `POST /purchases/{id}/cancel?shop_id=` |
| `recordPayment` | `POST /purchases/{id}/clear-outstanding?shop_id=` |
| `createPurchaseReturn` | `POST /purchases/{id}/return?shop_id=` |

## 4. Old API integrations removed

Verified by grep in the supplier/purchase feature code:
- `/suppliers/by/shop/*`, `/suppliers/by/{shop}/*`, `/suppliers/outstanding`, `/suppliers/cleared-history/*`, `/suppliers/bulk`, `/suppliers/{shop}/bulk-delete`, `/suppliers/custom-fields*`.
- `/purchases/by/shop/*`, `/purchases/by/id/*`, `/purchases/payment`, `/purchases/returns`, `/purchase-fields*`, legacy PO/GRN/production purchase payloads.
- The supplier payment sheet no longer calls the legacy supplier outstanding endpoint (single payment path → no double clearing).

## 5. Files created and modified

Created
- `M4_API_MIGRATION_ANALYSIS.md`
- `M4_API_MIGRATION_FINAL_REPORT.md`

Modified (source)
- `lib/features/suppliers/data/mappers/supplier_dto_mapper.dart`
- `lib/features/suppliers/data/repositories/api_supplier_repository.dart`
- `lib/features/suppliers/presentation/widgets/supplier_record_payment_sheet.dart`
- `lib/features/purchases/data/mappers/purchase_dto_mapper.dart`
- `lib/features/purchases/data/repositories/api_purchase_repository.dart`

Modified (tests)
- `test/features/suppliers/api_supplier_repository_test.dart`
- `test/features/purchases/api_purchase_repository_test.dart`
- `test/features/purchases/purchase_phase1_regression_test.dart`
- `test/phase5_inventory_products_suppliers_digital_store_test.dart`
- `test/phase6_secondary_pages_exports_bulk_ops_test.dart`

## 6. Test results

| Check | Result |
|---|---|
| `flutter analyze` | **No issues found** |
| M4 supplier + purchase + phase5 subset | **48 passed** |
| Phase 6 cross-feature file | **14 passed** |
| M2 regression (settings + digital store) | **72 passed** |
| M3 regression (products + inventory) | **21 passed** |
| Full suite | **411 passed / 3 failed** |

The 3 remaining failures are the pre-existing dashboard/analytics tests tracked for M7. They were neither modified nor suppressed.

## 7. Live Gateway smoke results

Against the running Gateway (`http://127.0.0.1:8080/api/v1`) with a fresh dev user/shop: **19/19 checks passed**.

- `POST /suppliers` (generated `ui_id`), `GET /suppliers/shop/{id}`, `GET /suppliers/{id}`, `PATCH /suppliers/{id}`.
- `POST /purchases` (generated `ui_id`), `GET /purchases/{id}`, `GET /purchases/shop/{id}`.
- Supplier `has_outstanding` set by the purchase.
- Payment recorded via `POST /purchases/{id}/clear-outstanding`; payment history returned by `GET /purchases/payments/supplier/{id}`.
- `POST /purchases/{id}/return` deducts inventory.
- Second purchase then `POST /purchases/{id}/cancel` reverses inventory and returns `status=CANCELLED`.

## 8. Purchase-to-inventory workflow verification

Verified in backend source and live:
- `POST /purchases` performs inventory stock-in, activates tracked products, records payment history and updates supplier outstanding. The client does **not** call stock-in again.
- Live: opening stock 5 → purchase +3 = 8; the stock movement ledger grew by **exactly 1** (no duplicate movements).
- Live: return 1 → 7; second purchase 2 → 9; cancel → 7.
- `PATCH /purchases/{id}` reconciles inventory deltas server-side.

## 9. Remaining unsupported endpoints

- Supplier delete / bulk delete (no backend route) → 501.
- Supplier direct balance edits (no backend route) → 501; use invoice-scoped clear-outstanding.
- Custom-field update/delete → 501.
- Purchase Orders, GRN receiving, production entries, `PO_VIEW` listing → 501 / empty list.
- Purchase custom fields → 501 (read returns empty).
- Purchase hard delete → 501 (cancel instead).

## 10. Remaining blockers

1. Dashboard/analytics (3 failing tests) is M7 scope.
2. PO/GRN/production workflows cannot be represented until the backend adds those entities.
3. Purchase custom fields need a backend `purchase` custom-field entity type.

## 11. Final status

**M4: PASS** for all required M4 checks with supporting evidence (analyzer clean, M4 tests green, M2/M3 regression green, full suite only the 3 tracked M7 failures, and 19/19 live Gateway checks including purchase-to-inventory and no duplicate stock movements).
