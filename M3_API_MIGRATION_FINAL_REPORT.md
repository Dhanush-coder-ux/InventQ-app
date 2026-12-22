# M3 API Migration Final Report — Products, Categories, Inventory, Stock Movements

Date: 2026-12-17
Scope: `mobile_app` only. React (`market-place`) and backend services were references, not modified.
Analysis: `M3_API_MIGRATION_ANALYSIS.md`.

## 1. Features completed

| Area | Delivered |
|---|---|
| Products | Shop listing, detail (variants/batches/serials/images), create, partial update, image upload (up to 3), barcode/SKU read & barcode lookup, client-side filtering/sorting, bulk import |
| Categories | Catalog listing/creation via `inventq-utility-service` (global + per-shop custom), filtering; update/delete explicitly unsupported (no routes) |
| Inventory | Stock listing/current quantities merged from Inventory Service, low-stock/out-of-stock status, KPI summary, shop isolation, storage location, variants/batches/serials |
| Stock Movements | Shop ledger listing, detail by ID, client-side type/date/direction/search filtering, product name/SKU enrichment |
| Stock Adjustments | Per-line `POST /stock-movements/adjust` with signed delta, reason and idempotency key |
| Barcode workflows | Product/variant barcode parsing, barcode/SKU product lookup through `/products/search` |
| Unsupported operations | Explicit `ApiException(501)` with no HTTP call (see §7) |

## 2. Endpoints integrated

### Product Service
- `GET /products/shop/{shop_id}` (list; `limit`, `offset`)
- `GET /products/{product_id}?shop_id=`
- `POST /products` (`X-Idempotency-Key`)
- `PATCH /products/{product_id}?shop_id=`
- `POST /products/{product_id}/images?shop_id=` (multipart `files`)
- `POST /products/bulk-import`
- `GET /products/search?shop_id=&q=`
- `POST /products/activate`

### Inventory Service
- `GET /inventory/shop/{shop_id}`
- `GET /inventory/product/{product_id}?shop_id=`
- `POST /inventory/stock-in` (opening stock, batches, serials)
- `POST /inventory/bulk-import`
- `POST /inventory/adjust` (backend internal; exposed via stock movements)

### Stock Movement Service
- `GET /stock-movements/shop/{shop_id}` (`product_id`, `source_type`, `source_id`, `limit`, `offset`)
- `GET /stock-movements/{movement_id}?shop_id=`
- `POST /stock-movements/adjust` (`X-Idempotency-Key`)

### Utility Service
- `GET /catalog/product-categories?shop_id=`
- `POST /catalog/shops/{shop_id}/custom-categories`
- `GET /catalog/units`, `POST /catalog/units`
- `GET/POST /custom-fields/definitions`, `GET/POST /custom-fields/values`

## 3. React → Flutter mapping

| React | Flutter | Match |
|---|---|---|
| `productApi.listByShop` + inventory list | `ApiProductRepository.getProducts` (products + inventory merge) | Yes |
| `productApi.getById` + `inventoryApi.getByProduct` | `getProductById` | Yes |
| `productApi.search` | `getProductByBarcode` (`/products/search`) | Yes |
| `productApi.create` | `createProduct` (`POST /products` then opening stock-in + activate) | Yes |
| `productApi.update` | `updateProduct` (`PATCH`) | Yes |
| `productApi.uploadImages` | `uploadProductImages` | Yes |
| `productApi.bulkImport` / `inventoryApi.bulkImport` | `bulkImportProducts` (`/inventory/bulk-import`) | Yes |
| `productApi.setActive` | `PATCH is_active` in update payload | Yes |
| `productApi.getSchema/toggleSchemaField` | no Flutter surface; unsupported | Yes (both unsupported) |
| `inventoryApi.listByShop` | `getStockItems` (via product stock merge) | Yes |
| `stockMovementsApi.listByShop` | `getStockMovements` | Yes |
| `stockMovementsApi.getById` | `getStockMovementById` | Yes |
| `stockMovAdjApi.createStockMovAdj` | `submitStockAdjustment` | Yes |
| `stockMovAdjApi.deleteStockMovAdj` | no delete surface; backend has no delete | Yes (unsupported) |

## 4. Files created / modified

Created
- `M3_API_MIGRATION_ANALYSIS.md`
- `M3_API_MIGRATION_FINAL_REPORT.md`

Modified (source)
- `lib/features/products/data/mappers/product_dto_mapper.dart` — flat product/variant/inventory parsing, new create/update payloads, opening-stock payloads, movement history mapping.
- `lib/features/products/data/repositories/api_product_repository.dart` — rewritten against product/inventory/catalog/custom-field/stock-movement APIs; 501s for unsupported.
- `lib/features/inventory/data/mappers/inventory_dto_mapper.dart` — ledger-record parsing (`source_type`, `change_qty`, before/after, reason).
- `lib/features/inventory/data/repositories/api_inventory_repository.dart` — stock movement list/detail and adjustment endpoints.

Modified (tests)
- `test/features/products/api_product_repository_test.dart`
- `test/features/inventory/api_inventory_repository_test.dart`
- `test/features/settings/api_settings_repository_test.dart` (product-count fixture only)
- `test/phase5_inventory_products_suppliers_digital_store_test.dart`
- `test/phase6_secondary_pages_exports_bulk_ops_test.dart`

## 5. Old API integrations removed

From the M3 feature code (verified by grep, zero remaining references):
- `/inventories/*` (legacy inventory CRUD, custom fields, export, upload, check-name, names, bulk-delete)
- `/stockmovadj/*` and `/stockmovadj/cart/*`
- `/utilities/shop-categories`, `/utilities/shop-units` (product repo now uses `/catalog/*`)
- `/purchase-fields`, `/inventories/custom-fields` (product custom values now `/custom-fields/values`)
- Auto-creation of empty shop categories/units (`POST .../shop-categories/{id}`) removed; catalog is global/per-shop and read-only for empty state.

## 6. Test & verification evidence

| Check | Result |
|---|---|
| `flutter analyze` (whole project) | **No issues found** |
| `flutter test test/features/products test/features/inventory` | **21 passed** |
| Cross-feature: phase5 + phase6 + settings API | **33 passed** |
| M2 regression: `test/features/settings test/features/digital_store` | **72 passed** |
| Full suite | **411 passed / 3 failed** |
| Live API smoke (gateway `http://127.0.0.1:8080/api/v1`) | **26/26 checks passed** |

The 3 full-suite failures are the pre-existing dashboard/analytics tests tracked for M7 (`api_dashboard_repository_test.dart` ×2, `phase4_dashboard_analytics_test.dart` ×1). They were not modified or suppressed during M3.

### Live API verification (real backend, no mocks)
A fresh dev user/shop was created through the Gateway and the following real calls were exercised:
signup + `/auth/me`; `POST /shops`; `POST /sequences/init-shop`; `GET /sequences/prefixes`; `GET /sequences/shop/{id}`; `GET /catalog/product-categories`; `GET /catalog/units`; `POST /products` (SKU + EAN-13 barcode auto-generated); `GET /products/shop/{id}`; `GET /products/{id}`; `POST /inventory/stock-in`; `POST /products/activate`; `GET /inventory/shop/{id}` (available qty 5); `GET /inventory/product/{id}`; `POST /stock-movements/adjust` (after 5 → 7); `GET /stock-movements/shop/{id}`; `GET /stock-movements/{id}`; `PATCH /products/{id}`; `POST /custom-fields/definitions`; `POST /custom-fields/values`; `GET /custom-fields/values`; `GET /activity-logs/shop/{id}`.

Live finding: `POST /inventory/stock-in` does **not** activate the product; `POST /products/activate` is required before `POST /stock-movements/adjust` (which rejects inactive products with 422). The Flutter `createProduct` flow performs exactly this activation after opening stock.

## 7. Remaining unsupported endpoints (explicit 501, no HTTP call)

- `DELETE /products/{id}` / bulk delete — no backend route.
- Delete product images — only replacement via `POST /products/{id}/images?replace=true`.
- Product export/download — no export route in the new backend.
- Product schema get/toggle — `/schema` is not routed by the Gateway.
- Category/unit update & delete — no `PUT/DELETE` routes.
- Purchase custom-field scope — backend entity types are `customer|employee|product|supplier` only.
- Stock adjustment with batch/serial targeting — `/stock-movements/adjust` accepts only product/variant/delta/reason (totals still adjust correctly).

## 8. Outstanding issues

1. Dashboard/analytics tests (3) remain failing and are owned by M7; untouched here.
2. Product purchase-history enrichment on the detail screen is pending M4 (purchase APIs); it currently returns an empty list rather than mock data.
3. Product deletion/export UI actions will surface the explicit 501 until the backend adds routes.
4. Custom barcode/SKU entered in the form are not persisted: the backend generates them for SIMPLE products and variants (documented backend behavior).
5. Stock movement list is fetched with `limit=200`; deeper pagination is not exposed by the current Flutter repository interface.

## 9. Final status

**M3: PASS** for all required M3 checks with supporting evidence: analyzer clean, M3 unit tests green, M2 regression green, full suite only the 3 tracked M7 failures, and 26/26 live API checks against the running Gateway.
