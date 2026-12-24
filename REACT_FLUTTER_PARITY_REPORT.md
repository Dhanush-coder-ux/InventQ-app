# InventQ — React to Flutter Parity Report

**Date:** 2026-12-24  
**React Source of Truth:** `d:\InventQ\market-place` (commits `ff223bd`, `45d45e2`, `3bb390d` — diff `d514e38..3bb390d`, **49 files**, `+1014 / -463`)  
**Flutter Target:** `d:\InventQ\mobile_app` *(note: prompt referenced `market-place/mobile_app/`; actual Flutter project resides at `d:\InventQ\mobile_app`)*  
**Production Flags Verified:** `--dart-define=APP_ENV=prod --dart-define=USE_MOCK_DATA=false` → resolves `https://gateway.inventq.in/api/v1` with `DataSourceMode.live` in `lib/core/config/api_config.dart`.

---

## 1. Change Analysis (All 49 Modified React Files)

| Area | React Files | Key Business Logic / API Change |
|---|---|---|
| Common Import/Export | `ExcelImportModal.tsx`, `export.ts` | Product & inventory imports queue via `POST /api/v1/automations/jobs/import` (batches of 100, background notification + email). Product export switched from `/products/export*` to `/inventory/export*`. |
| Common UI & History | `SuperUI.tsx`, `HistoryTables.tsx`, `LocationMapPicker.tsx`, `ActivityLogPage.tsx` | Added `STOCK_CREATED` / `CREATED` badge (`Stock Created`). `ProductPurchasesTable` & `SupplierPurchasesTable` prefer `stockAfter` and gate GST breakdown by `isGstRegistered`. `LocationMapPicker` prevents stale reverse-geocode races & syncs external lat/lng. `ActivityLogPage` resolves human names for custom fields. |
| Notifications | `notification.ts`, `NotificationContext.tsx`, `NotificationsPage.tsx` | Replaced 501 stubs with real `PATCH /notifications/read-all`, `DELETE /notifications/{id}`, and `DELETE /notifications/clear-all`. Added optimistic local state updates, `automation.data_export` / `automation.data_import` toasts (warning when `failed_count > 0`), and blob export download button (`download_url`). |
| RBAC & Shop | `rbac.ts`, `shop.ts`, `shopHelpers.ts` | `ADMIN` allowed `DELETE /notifications*`. `BILLER` allowed `GET` on shops/products/inventory/utility/custom-fields/catalog/subscriptions and full `/notifications` access. Added `deleteShop`. `fetchMyShops` wrapped `getShopsByUser` in `try/catch`. |
| Products & Inventory | `openapi.ts`, `product.ts`, `inventory.ts`, `productInventoryMappers.ts`, `ProductForm.tsx`, `ProductDetail.tsx`, `ProductInfos.tsx`, `ProductSearch.tsx`, `StockTree.tsx`, `StockMovement.tsx` | Added `buy_price_tax_inclusive` (default **`true`**, unless `gst_type === "EXCLUSIVE"` or explicit `false`) & `gst_type` across product/variant/inventory/batch DTOs and `ProductForm`. Propagated `not_tracked_type`. Added `Update Stock` modal for `LIMITED` untracked products. `ProductInfos` default KPI changed to `All Products` and delete uses `DELETE /products/{id}`. `StockTree` treats `LIMITED` untracked items as real stock (not "Not tracked"). `StockMovement` removed Source/Destination cards from drawer. |
| Purchases & GRN | `phase7Mappers.ts`, `GrnForm.tsx`, `Purchase.tsx`, `PurchaseDetail.tsx`, `PurchaseHistory.tsx`, `PurchaseSearch.tsx` | **Critical formula change:** Additional charges are **no longer added to `grandTotal` or `lineTotal`** (they allocate only into `effectiveUnitCost` / `landedCostPerUnit`). `PurchaseDetail` added **Sell Price** column (with GST breakdown when `isGstRegistered`) and prefers stock movement `after_qty`. Added Refresh buttons. Empty searches load initial 15 items. |
| Sales & Billing | `SaleDetailPage.tsx`, `SaleSearch.tsx`, `SalesPage.tsx`, `ReturnRequestsPage.tsx`, `InvoiceRenderer.tsx`, `InvoiceTemplateSettings.tsx` | **Critical formula change:** `displayUnitPrice` adds back `billDiscountShare / qty` when `!calc?.price` and `unitPrice * qty ≈ finalInclusive`. `SaleDetailPage` gates GST rows/columns/badges by `isGstRegistered`. `SalesPage` uses real `delivery_fee`. `InvoiceRenderer` moves Payment & Amount in Words left alongside Totals Breakdown right. Removed `mfr` from `ATTRS`. |
| Customers | `customer.ts`, `CustomerFormPage.tsx`, `CustomerList.tsx`, `CustomerSearch.tsx` | Enabled `DELETE /customers/{id}`. Combined First/Last Name into single **`Full Name`** field. Added Refresh button. Empty search loads initial 15. |
| Suppliers | `supplier.ts`, `Supplier.tsx`, `SupplierDetail.tsx`, `SupplierForm.tsx` | Enabled `DELETE /suppliers/{id}`. `Supplier` list shows formatted `₹0.00` instead of `Cleared`/`Has Due`. `SupplierDetail` enriches purchases with `stockAfter` from stock movements. `SupplierForm` renamed section to `Tax & Status` and removed `Internal Notes`. |
| Employees | `employee.ts`, `EmployeeSearch.tsx`, `employeeIntegration.test.ts` | Enabled `DELETE /employees/{id}`. Empty search loads initial 15. |
| Digital Store | `DeliverySamples.tsx` *(new)*, `Step3DeliveryOptions.tsx`, `Deliveryinfo.tsx`, `DigitalStoreForm.tsx` | New `DeliverySamples` component renders 3 distance tiers (`base + n*step`), formats `<1 km` as `m`, flags `Outside radius`, adds km helper text & unit warning (`radius > 200`, `base > 100`, or `base > radius`). Updated label to `Fee per extra step`. `DigitalStoreForm` loads full `delivery_options`, sends valid shop lat/lng, and includes pickup `radius`/`min_order_amount`. |

---

## 2. Feature Mapping & Implementation Summary

### Flutter Files Created / Modified
- **Created:**
  - `lib/features/digital_store/presentation/widgets/delivery_samples.dart` — 1:1 Dart port of `DeliverySamples.tsx` (distance formatting, outside-radius state, km hint, unit mismatch warning).
  - `REACT_FLUTTER_PARITY_REPORT.md` — this report.
- **Modified:**
  - `lib/core/constants/api_endpoints.dart` — added `automationImport`, `notificationsReadAll`, `notificationById`, `notificationsClearAll`.
  - `lib/core/widgets/excel_import_sheet.dart` — updated completion toast for queued product/inventory background imports (batches of 100).
  - `lib/features/notifications/data/mappers/notification_dto_mapper.dart` — parsed `eventType`, `downloadUrl`, `downloadFilename`, `failedCount`; mapped `automation.data_export` / `automation.data_import` / `automation.analytics_sync_completed` toast severities.
  - `lib/features/notifications/data/providers/notification_providers.dart` — extended `AppNotificationItem` and updated `markAllAsRead`, `deleteNotification`, `clearAll` state updates to work in live mode.
  - `lib/features/notifications/data/repositories/notification_repository.dart` — replaced 501 stubs and sequential read-loop with real `PATCH /notifications/read-all`, `DELETE /notifications/{id}`, and `DELETE /notifications/clear-all`.
  - `lib/features/notifications/presentation/screens/notifications_screen.dart` — enabled **Clear all** and per-item **Delete** in live mode; added authenticated **Download `{filename}`** button for export notifications.
  - `lib/features/products/data/mappers/product_dto_mapper.dart` — resolved `buyPriceTaxInclusive` (default **`true`**, honoring `gst_type == 'EXCLUSIVE'`); sent `buy_price_tax_inclusive` on create/update when `!trackStock`.
  - `lib/features/products/data/repositories/api_product_repository.dart` — enabled `DELETE /products/{id}`; switched `bulkImportProducts` to queue via `POST /automations/jobs/import` (`service: 'product'`).
  - `lib/features/products/presentation/screens/product_form_screen.dart` — default `_buyPriceTaxInclusive = true`.
  - `lib/features/products/presentation/screens/products_screen.dart` — switched live export `servicePath` from `'/products'` to `'/inventory'`; enabled delete action in live mode.
  - `lib/features/products/presentation/screens/product_detail_screen.dart` — enabled delete in live mode; added **Update Stock** button & dialog for `LIMITED` untracked products (supports simple & per-variant `stock_qty`).
  - `lib/features/inventory/data/models/stock_movement_model.dart` — added `MovementType.stockCreated` (`Stock Created`).
  - `lib/features/inventory/data/mappers/inventory_dto_mapper.dart` — mapped `STOCK_CREATED`/`STOCK CREATED`/`CREATED` → `MovementType.stockCreated`; passed `notTrackedType` to `StockItemModel`.
  - `lib/features/inventory/data/models/stock_item_model.dart` — added `notTrackedType`; `stockStatus` evaluates real stock for `LIMITED` untracked items instead of returning `notTracked`.
  - `lib/features/inventory/data/repositories/api_inventory_repository.dart` — switched `bulkImportInventory` to queue via `POST /automations/jobs/import` (`service: 'inventory'`).
  - `lib/features/inventory/presentation/screens/stock_movement_detail_screen.dart` — removed `LOGISTICS & ROUTING` (`SOURCE LOCATION` / `DESTINATION`) card matching `StockMovement.tsx`.
  - `lib/features/purchases/utils/purchase_calculator.dart` — changed `includeChargesInGrandTotal` default to **`false`** (charges allocate into `landedCostPerUnit` only, matching React `phase7Mappers.ts`, `GrnForm.tsx`, `PurchaseDetail.tsx`, and aligning with `purchase_calculator_test.dart`).
  - `lib/features/purchases/presentation/screens/purchase_order_form_screen.dart` — passed `includeChargesInGrandTotal: false` (3 call sites).
  - `lib/features/purchases/presentation/screens/receive_goods_screen.dart` — passed `includeChargesInGrandTotal: false`.
  - `lib/features/purchases/presentation/screens/purchase_detail_screen.dart` — added **Sell Price** display (with GST breakdown when `po.isGstRegistered && item.gstRate > 0`).
  - `lib/features/sales/data/mappers/order_dto_mapper.dart` — implemented `displayUnitPrice` adjustment when `!hasCalcPrice && billDiscountShare > 0 && |unitPrice*qty - finalIncl| < 0.05`.
  - `lib/features/sales/presentation/widgets/sale_overview_tab.dart` — gated `Taxable Base` and `GST Amount (Inclusive)` by `isGstRegistered`.
  - `lib/features/sales/presentation/widgets/sale_items_tab.dart` — gated `GST %` badge and `Taxable` / `GST/Unit` row by `isGstRegistered`.
  - `lib/features/billing/presentation/screens/invoice_preview_screen.dart` — added **Payment** breakdown beside **Totals Breakdown** (stacked on narrow screens), added **Delivery Fee** row when `> 0`, moved **Amount in words** under Payment matching `InvoiceRenderer.tsx`.
  - `lib/features/customers/data/repositories/api_customer_repository.dart` — enabled `DELETE /customers/{id}?shop_id=...`.
  - `lib/features/suppliers/data/repositories/api_supplier_repository.dart` — enabled `DELETE /suppliers/{id}?shop_id=...`.
  - `lib/features/suppliers/presentation/screens/suppliers_screen.dart` — always renders formatted currency (`₹0.00`) instead of `Cleared`.
  - `lib/features/suppliers/presentation/screens/supplier_form_screen.dart` — removed `Internal Notes` input (existing `internalNotes` preserved on edit).
  - `lib/features/employees/data/repositories/api_employee_repository.dart` — enabled `DELETE /employees/{id}?shop_id=...` and `bulkDeleteEmployees`.
  - `lib/features/digital_store/presentation/screens/delivery_preferences_screen.dart` — integrated `DeliverySamples`, updated helper copy (`Use km. Enter 0.5 for 500 m.`), renamed label to `Fee per extra step (₹)`.
  - `lib/features/digital_store/presentation/screens/setup_digital_store_screen.dart` — integrated live-updating `DeliverySamples` preview in Step 3.

### Previously Aligned (Confirmed No Additional Change Needed)
- `customer_form_screen.dart`: already uses a single `Full Name *` field.
- `products_screen.dart`: already defaults KPI to `All Products`.
- `order_dto_mapper.dart`: already parses `deliveryFee`.
- `api_digital_store_repository.dart`: already sends `min_order_amount` and `radius` on `PICKUP_ONLY`.
- `role_permission_model.dart`: `BILLER` already includes `products`, `inventory`, `customers`, `billing`, `sales`, `onlineOrders`, `dashboard`.
- `invoice_template_settings_screen.dart`: `mfr` option already absent from UI.
- `lib/core/config/api_config.dart`: production URL `https://gateway.inventq.in/api/v1` and `USE_MOCK_DATA=false` already correctly configured.

---

## 3. Business Logic Changes Summary
1. **Purchase Grand Total vs Landed Cost:**
   - `grandTotal = round(subtotal + totalGst)` (additional transport/other charges are excluded from `grandTotal` and `lineTotal`).
   - `landedCostPerUnit = isGstRegistered ? (baseCost + allocPerUnit) : (baseCost + gstPerUnit + allocPerUnit)`.
   - Matches React `phase7Mappers.ts`, `GrnForm.tsx`, `PurchaseDetail.tsx`, and existing `test/features/purchases/purchase_calculator_test.dart` (`expect(summary.grandTotal, 1180.0)` with `transportCharge: 100.0`).
2. **Buy Price Tax Inclusive Default:**
   - Resolves `buy_price_tax_inclusive` using explicit field → `gst_type == 'EXCLUSIVE' ? false : true` (defaults `true`).
   - Sends `buy_price_tax_inclusive` in product create/update payloads when `trackStock == false`.
3. **Sale Unit Price Pre-Bill-Discount Adjustment:**
   - When `matchedCalc['price'] == null`, `billShare > 0`, `qty > 0`, and `|(unitPrice * qty) - finalIncl| < 0.05`, displays `unitPrice + (billShare / qty)`.
4. **GST Registration UI Gating:**
   - Sales Detail Overview (`Taxable Base`, `GST Amount`) and Items (`GST %` badge, `Taxable`, `GST/Unit`) now hide cleanly when `!isGstRegistered`.
5. **Untracked `LIMITED` Stock Behavior:**
   - `StockItemModel.stockStatus` evaluates real stock levels (`inStock` / `lowStock` / `outOfStock`) instead of `notTracked`.
   - `ProductDetailScreen` shows `Update Stock` button/modal updating simple `stock_qty` or per-variant `variants[].stock_qty`.
6. **Digital Store Delivery Samples:**
   - Tiers: `n ∈ {0, 1, 2}`, `km = round6(base + n * step)`, fee = `fee + n * extra`, formatted as `m` when `0 < km < 1`, else `km`. Displays `Outside radius` when `radius > 0 && km > radius`.

---

## 4. API Integration Status
| Endpoint | Method | Status in Flutter |
|---|---|---|
| `/api/v1/automations/jobs/import` | `POST` | Wired for `product` & `inventory` background import |
| `/api/v1/inventory/export/fields`, `/export` | `GET`/`POST` | Wired for Products list export (replaces `/products/export*`) |
| `/api/v1/notifications/read-all` | `PATCH` | Wired |
| `/api/v1/notifications/{id}` | `DELETE` | Wired |
| `/api/v1/notifications/clear-all` | `DELETE` | Wired |
| `/api/v1/products/{id}?shop_id=...` | `DELETE` | Wired |
| `/api/v1/customers/{id}?shop_id=...` | `DELETE` | Wired |
| `/api/v1/suppliers/{id}?shop_id=...` | `DELETE` | Wired |
| `/api/v1/employees/{id}?shop_id=...` | `DELETE` | Wired |
| `/api/v1/automations/jobs/analytics-sync?shop_id=...` | `POST` | Wired *(from previous turn)* |
| `/api/v1/shops/{id}/with-digital` | `GET` | Wired in `ApiDigitalStoreRepository` |
| `/api/v1/shops/{id}` | `PATCH` | Wired for flat shop updates in `ApiDigitalStoreRepository` |
| `/api/v1/shops/{id}/digital-store` | `PUT` | Wired for storefront, hours, delivery, return policy, vacation |
| `/api/v1/shops/{id}/announcements/{annId}/image` | `POST` | Wired (`uploadAnnouncementImage`, multipart field `'image'`) |

> **React & backend untouched:** `git status --short` in `d:\InventQ\market-place` confirmed zero local modifications.

---

## 5. Testing Results (Automated Verification)
- **`flutter analyze`:** **PASS** — `No issues found! (ran in 13.1s)` (exit code `0`).
- **`flutter test test/features/purchases/purchase_calculator_test.dart`:** **PASS** — `+6: All tests passed!`.
- **`flutter test --reporter expanded`:** **PASS** — **`+446 ~4: All tests passed!`** (exit code `0`, `1m12s`). All 30 earlier failures (8 outdated `501`/`503` contract assertions, 15 parity/widget mismatches including Digital Store v2 contract & Supplier Ledger ref, and 7 `RenderFlex` overflows) were fixed and verified green.
- **4 skipped tests (opt-in live gateway suites only):**
  - `test/m6_live_gateway_test.dart` (`M6_LIVE_TEST=true`)
  - `test/m7_live_gateway_test.dart` (`M7_LIVE_TEST=true`)
  - `test/m8_live_gateway_test.dart` (`M8_LIVE_TEST=true`)
  - `test/m9_live_ui_test.dart` (`M9_LIVE_UI_TEST=true`)
- **Production release APK build:** **PASS** — `flutter build apk --release --dart-define=APP_ENV=prod --dart-define=USE_MOCK_DATA=false` → `build\app\outputs\flutter-apk\app-release.apk` (`96.0 MB`, exit code `0`, `96.9s`).
- **Live Backend API / Physical Device Smoke Testing:** **Not yet run** in this turn (automated unit/widget tests do not substitute for live gateway verification).

---

## 6. Remaining Gaps & Recommended Live Checks
1. **Live backend & device verification:** Install `build\app\outputs\flutter-apk\app-release.apk` (or run `M6`/`M7`/`M8`/`M9_LIVE_TEST`) against dev/prod gateway to smoke-test Digital Store v2 save/load, announcement image upload/clear, delete endpoints, notification `read-all`/`clear-all`/export download, background Excel import queue, and `Sync Analytics` (verify stock movement totals remain idempotent).
2. **`ActivityLogPage` custom field name resolution:** Flutter's `activity_log_screen.dart` displays `entityName` or module label and does not yet maintain a `customFieldMap` lookup table by `entity_id`.
3. **Purchase/Supplier `stockAfter` from Stock Movements:** `purchase_detail_screen.dart` and `supplier_detail_screen.dart` display backend-provided `stocksAfter`; enriching missing `stocksAfter` via an extra `GET /stock-movements/shop/{shopId}?source_id=...` call is optional if backend projections omit it.
4. **Notification WebSocket real-time toasts:** Live WebSocket (`enableWebSocket: false` in `notification_providers.dart`) relies on 15s polling; toast types and download buttons work for both polling and WebSocket frames.
5. **Bulk selection delete on Products screen:** Single-item delete works in live mode; bulk selection toolbar remains gated on `isDemo`.
6. **LocationMapPicker:** Flutter app does not include an embedded Leaflet/interactive map picker widget (uses address fields directly).

---

## 7. Completion Matrix

*(Statuses follow the requested taxonomy: live gateway/device verification is still pending.)*

| Module | React Analysis | Flutter Implementation | Testing | Status |
|---|---|---|---|---|
| Products | Done (`ff223bd..3bb390d`) | Done (tax-incl default, Update Stock, delete, `/inventory` export, queued import, `ProductCard` overflow fix) | `flutter analyze` + 446 tests PASS; live pending | Completed and verified *(automated)* |
| Inventory | Done | Done (`STOCK_CREATED`, `LIMITED` status, queued import, drawer cleanup) | `flutter analyze` + 446 tests PASS; live pending | Completed and verified *(automated)* |
| Purchases | Done | Done (grand total math, GRN math, Sell Price GST display) | `flutter analyze` + 446 tests PASS; live pending | Completed and verified *(automated)* |
| Sales | Done | Done (`displayUnitPrice`, GST gating, `delivery_fee`) | `flutter analyze` + 446 tests PASS; live pending | Completed and verified *(automated)* |
| Billing | Done | Done (Payment + Amount in words + Delivery Fee layout, interpolation lint fix) | `flutter analyze` + 446 tests PASS; live pending | Completed and verified *(automated)* |
| Customers | Done | Done (`Full Name`, `DELETE` API) | `flutter analyze` + 446 tests PASS; live pending | Completed and verified *(automated)* |
| Suppliers | Done | Done (`DELETE` API, `₹0.00` display, removed Notes input, ledger ref fix) | `flutter analyze` + 446 tests PASS; live pending | Completed and verified *(automated)* |
| Digital Store | Done | Done (v2 contract, `uploadAnnouncementImage`, `DeliverySamples`, helper copy, wizard preview) | `flutter analyze` + 446 tests PASS; live pending | Completed and verified *(automated)* |
| Notifications | Done | Done (`read-all`, `delete`, `clear-all`, export download button, toast types) | `flutter analyze` + 446 tests PASS; live pending | Completed and verified *(automated)* |
| Orders/Returns | Done | Verified (pull-to-refresh; API aligned) | `flutter analyze` + 446 tests PASS; live pending | Completed and verified *(automated)* |
| Employees/RBAC | Done | Done (`DELETE` API & bulk delete; `BILLER` matrix verified) | `flutter analyze` + 446 tests PASS; live pending | Completed and verified *(automated)* |
| Common Components | Done | Done (import queue toast, export path; `LocationMapPicker` & `customFieldMap` in Activity Log not ported) | `flutter analyze` + 446 tests PASS; live pending | Partially implemented |
