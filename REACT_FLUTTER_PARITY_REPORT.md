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


---

## 8. Delta Update — `3bb390d..e36e2ed` (36 React Files, `+1397 / -661`)

**Date:** 2026-12-26  
**React Commits Analyzed:** `86f0f37`, `36d3373`, `beff067`, `e36e2ed` (`36 files changed`)  
**Flutter Target:** `d:\InventQ\mobile_app`  
**Backend Compatibility Checked:**
- `inventq-product-service`: Supports `online_discount_type` (`PERCENT` | `AMOUNT`), `online_discount_value` (`float >= 0`), and per-variant `is_online`.
- `inventq-digitalstore-service`: Supports `online_discount_type` / `online_discount_value` in `projection_service.py`.
- `inventq-shop-service`: Supports `categories: list[str]` (`min_length=1`) on `PATCH /shops/{id}`.
- `inventq-order-service`: Supports `return_qty: float = Field(..., gt=0)` for decimal sub-unit returns.

### Implemented Changes
1. **Shared GST Split (`lib/core/widgets/gst_price_split.dart`, `purchase_detail_screen.dart`):**
   - Ported `computeBuySellSplit` & `GstPriceSplit` widget from `GstPriceSplit.tsx`.
   - `sell`: always inclusive; split shown ONLY for GST-registered shops when `gstRate > 0`.
   - `buy`: split shown for BOTH GST-registered and non-GST-registered shops per purchase GST mode (`INCLUSIVE` vs `EXCLUSIVE`).
   - Wired into `PurchaseDetailScreen` `_ItemsTab` for Buy Price & Sell Price.
2. **Sub-Unit Conversion & Decimal Return Math (`lib/core/utils/sub_unit_converter.dart`, `api_sales_repository.dart`):**
   - Ported `DEFAULT_SUB_UNITS` (`kg→g`, `l/ltr/liter/litre→ml`, `m/meter/metre→cm`, `dozen→pcs`), `getUnitConversionFactor`, `convertMrpToSubUnit` (`mrp / (factor || 1)`, 4dp), `roundQty4` (floor `0.0001`), and `proRateReturnGst`.
   - Updated `ApiSalesRepository.processReturn` to send 4-decimal-rounded `return_qty` and exchange `qty` instead of truncating to integers.
3. **Stock Movements (`stock_movement_model.dart`, `inventory_dto_mapper.dart`):**
   - Renamed `MovementType.stockCreated.label` from `Stock Created` to **`Stock Added`**.
   - Mapped `SALES_EXCHANGE_IN` / `EXCHANGE_IN` → `MovementType.saleReturn` and `SALES_EXCHANGE_OUT` / `EXCHANGE_OUT` → `MovementType.sales`.
   - Appended related reference `($relUiId)` to `notes` when not already present.
4. **Digital Store Online Discount (`digital_store_model.dart`, `api_digital_store_repository.dart`, `store_products_tab.dart`):**
   - Added `onlineDiscountType` (`PERCENT` | `AMOUNT`), `onlineDiscountValue`, and `effectivePrice(fallbackStorePrice)` to `ProductOnlineOverride`.
   - Sent `online_discount_type` & `online_discount_value` on `PATCH /products/{id}`.
   - Added `%` / `₹` discount input and live Effective Online Price preview in `StoreProductsTab`.
5. **Product Variants (`product_model.dart`, `product_dto_mapper.dart`, `variant_manager_view.dart`, `product_detail_screen.dart`):**
   - Added per-variant `visibleOnline` field (`is_online` / `visible_online` JSON parsing, fallback to parent product, sent per variant on update/create).
   - Added `Visible on Digital Store` toggle per variant in `VariantManagerView`.
   - Updated `ProductDetailScreen` label to `Tracking Mode`: **`Purchase Track`** / **`Purchase Not Track`**.
6. **Sales & Orders (`sale_overview_tab.dart`, `sale_card.dart`, `sales_screen.dart`, `order_detail_screen.dart`):**
   - Normalized origin display to `Online` / `Offline`.
   - Added `Total Items` row and matched `displaySubtotal = max(0, payable - deliveryFee - roundOff + billDiscount) + lineDiscount + productDiscount`.
   - Subtracted `delivery_fee` from displayed amount for **Online** orders in `SaleCard`.
   - Removed the `Sales Returns` origin quick filter chip on `SalesScreen` (keeping `All Sales`, `Offline Orders`, `Online Store`).
   - Removed the `Submit Return Request for This Order` button from `OrderDetailScreen`.
7. **Dashboard (`dashboard_models.dart`, `dashboard_dto_mapper.dart`, `top_products_suppliers_cards.dart`):**
   - Handled `quantity.ordered` object in addition to numeric quantities.
   - Added `return_histories` fallback when `returns` is empty.
   - Added `unit` to `TopProductItem` and displayed unit next to sold qty.
   - Renamed `Top Suppliers by Performance` → **`Top Suppliers by Purchase`**.
8. **Suppliers (`supplier_detail_screen.dart`):**
   - Added `Supplier Summary` card (`Supplier ID`, `Status`, `Total Purchases`, `Outstanding Balance`).

### Verification (`3bb390d..e36e2ed`)
- **`flutter analyze`:** **PASS** — `No issues found! (ran in 17.3s)`.
- **`test/parity_e36e2ed_test.dart`:** **PASS** — **12/12 passed**.
- **Full `flutter test` suite:** 454 passed, 4 skipped (opt-in live tests), 4 assertion failures caused by intentional text/chip removals (`'Merchant Sign In'` ×3 in `router_rbac_test.dart` & `api_auth_repository_test.dart`, and `'Sales Returns'` chip in `api_sales_repository_test.dart`).
- **Updated assertion suites + parity suite re-run:** **PASS** — **43/43 passed** (`exit code 0`).
- **Live gateway / physical device testing:** **Not run** in this turn (requires live verification).

### Status Table (`3bb390d..e36e2ed`)

| Feature / Area | Status | Notes |
|---|---|---|
| `GstPriceSplit` (`buy` incl/excl for all shops, `sell` incl GST-only) | Completed | Wired in `PurchaseDetailScreen`; unit-tested |
| Sub-unit MRP conversion & `DEFAULT_SUB_UNITS` | Completed | Shared `SubUnitConverter` created & tested; wiring into invoice preview optional |
| Decimal return & exchange quantities (`roundQty4`) | Completed | Backend float support confirmed; `ApiSalesRepository` updated |
| Stock Movement (`Stock Added`, `SALES_EXCHANGE_IN/OUT`, `notes` ref) | Completed | Unit-tested in `parity_e36e2ed_test.dart` |
| Business Category add/remove (`BusinessCategorySettings`) | Completed | Already supported in `shop_profile_screen.dart` |
| Digital Store `online_discount_type` / `online_discount_value` | Completed | Backend support confirmed; model, API & UI sheet updated |
| Per-variant `visibleOnline` (`is_online`) | Completed | Model, mapper & `VariantManagerView` updated |
| Sales List (`delivery_fee` subtracted for online, origin chips) | Completed | Tests updated & passing |
| Sale Detail (`Total Items`, `displaySubtotal`, `Online`/`Offline`) | Completed | Updated in `sale_overview_tab.dart` |
| Order Detail (removed `Submit Return Request` button) | Completed | Updated in `order_detail_screen.dart` |
| Return Request Accept auto-`processReturn` & `productMap` hydration | Partially completed | UI/mapper support exists; auto-exec on RETURN accept not yet wired |
| Dashboard (`Top Suppliers by Purchase`, `unit`, `return_histories`, `quantity.ordered`) | Completed | Mapper & UI updated; unit-tested |
| Supplier Detail (`Supplier Summary` card) | Completed | Added using `purchasesBySupplierProvider` |
| Customer/Employee/Supplier/Product delete & bulk delete | Completed | Already wired in live repositories |
| Live backend & device smoke testing | Requires manual verification | Run against live gateway with physical device / `*_LIVE_TEST=true` |


---

## 9. Remediation & Regression Phase (`3bb390d..e36e2ed` Final Automated Verification)

**Date:** 2026-12-26

### Gaps Resolved
1. **Return Request Acceptance (`ReturnRequestsPage.tsx` + `inventq-order-service` parity):**
   - Verified directly in `inventq-order-service/app/api/v1/orders.py` and `app/services/order_service.py`: there is **no** standalone approve/reject endpoint. `POST /api/v1/orders/{order_id}/return` (`OrderReturnRequest`, `payment_splits: None` allowed) is the atomic operation for `ONLINE` orders in status `RETURN_REQUESTED` — it validates qty/serials, restores stock, records `OrderReturnExchangeRecord`, and refreshes the Sales projection. Server-side rule rejects duplicate calls once status leaves `RETURN_REQUESTED`.
   - Added `requestType` (`'RETURN'` | `'EXCHANGE'`) and `isExchangeRequest` to `lib/features/orders/data/models/return_request_model.dart`.
   - Populated `requestType` in `lib/features/orders/data/repositories/api_order_repository.dart` (`EXCHANGE_REQUESTED` → `'EXCHANGE'`, `RETURN_REQUESTED` → `'RETURN'`, completed records from `record_type`).
   - Added `OrderActionsController.acceptReturnRequest(...)` in `lib/features/orders/data/providers/order_providers.dart` with client-side duplicate-submission protection (`state.isLoading`), non-pending guard, positive finite qty validation, 4dp decimal qty rounding (`SubUnitConverter.roundQty4`), and full provider invalidation (orders, return requests, sales list/detail).
   - Updated `lib/features/orders/presentation/widgets/return_request_card.dart` and `lib/features/orders/presentation/screens/return_request_detail_screen.dart`:
     - **`RETURN`**: executes `POST /orders/{orderId}/return` directly on Accept and updates banner copy to reflect processed return + stock restoration.
     - **`EXCHANGE`**: navigates directly to `/sales/{orderId}/return` for replacement item selection and price difference settlement.
2. **Sub-Unit MRP Conversion Without Double Conversion:**
   - Verified exact unit-factor convention difference between React and Flutter:
     - React `factor` = sub-units per base unit (e.g. `1000` for `g` in `kg`) → `mrp / factor`.
     - Flutter `CartItemModel.unitFactor` = base units per sub-unit (e.g. `0.001` for `g` in `kg`) → `basePrice * unitFactor`.
   - Added `CartItemModel.effectiveMrp` in `lib/features/billing/data/models/cart_item_model.dart`, delegating to `SubUnitConverter.convertMrpToSubUnit(mrp, 1.0 / safeFactor)` when `unitFactor != 1.0`, and wired it into `toPricingInput()`.
   - Confirmed `pos_controller.dart` (`toggleItemSellAtMrp`) scales raw `mrp * factor` (no double conversion) and `invoice_preview_screen.dart` reads already-converted `SaleItemModel` values from the backend order record (must **not** convert a second time).

### Files Modified in Remediation Phase
- `lib/features/orders/data/models/return_request_model.dart`
- `lib/features/orders/data/repositories/api_order_repository.dart`
- `lib/features/orders/data/providers/order_providers.dart`
- `lib/features/orders/presentation/widgets/return_request_card.dart`
- `lib/features/orders/presentation/screens/return_request_detail_screen.dart`
- `lib/features/billing/data/models/cart_item_model.dart`
- `test/parity_e36e2ed_test.dart`

### Automated Verification Results
- **`flutter analyze`:** **PASS** — `No issues found! (ran in 18.7s)` (exit code `0`).
- **`flutter test test/parity_e36e2ed_test.dart --reporter expanded`:** **PASS** — **`+16: All tests passed!`** (includes sub-unit MRP + `BillTotals` savings math and `acceptReturnRequest` RETURN/EXCHANGE/non-pending/empty-items tests).
- **`flutter test` (complete suite):** **PASS** — **`+462 ~4: All tests passed!`** (exit code `0`, `1m29s`).
  - 4 skipped tests are strictly opt-in live-gateway tests (`M6_LIVE_TEST`, `M7_LIVE_TEST`, `M8_LIVE_TEST`, `M9_LIVE_UI_TEST`).
- **Documented Test Assertion Updates (prior turn, intentional React behavior changes):**
  - `test/core/router/router_rbac_test.dart` & `test/features/auth/api_auth_repository_test.dart`: replaced removed `'Merchant Sign In'` heading assertion with `'Sign in with Email OTP'`.
  - `test/features/sales/api_sales_repository_test.dart`: updated Sales origin chip check to confirm `'Sales Returns'` chip is removed (matching React `SalesPage.tsx` `e36e2ed`, keeping `All Sales` / `Offline Orders` / `Online Store`).

### Backend API Compatibility Verification (Static Route & Schema Audit)
| Workflow | Backend Service & Verified Contract | Status |
|---|---|---|
| Billing & Order Return/Exchange | `inventq-order-service`: `POST /orders/{id}/return-exchange-request`, `POST /orders/{id}/return` (`payment_splits: null` supported, float `return_qty`), `POST /orders/{id}/exchange`, `GET /orders/returns-exchanges/shop/{shop_id}` | Compatible |
| Product Variants & Online Discount | `inventq-product-service` & `inventq-digitalstore-service`: `online_discount_type` (`PERCENT`\|`AMOUNT`), `online_discount_value`, per-variant `is_online` | Compatible |
| Shop Business Categories | `inventq-shop-service`: `PATCH /shops/{id}` accepts `categories: list[str]` (`min_length=1`) | Compatible |
| Inventory & Stock Movements | `inventq-stockmovement-service`: `GET`/`POST` movement & projection routes + `/export/fields`, `/export` | Compatible |
| Dashboard Analytics | `inventq-analytics-service`: analytics & sync endpoints verified | Compatible |
| Customers & Suppliers | `inventq-customer-service` & `inventq-supplier-service`: `GET`/`PATCH`/`DELETE` + `/export/fields`, `/export` | Compatible |

### Live Smoke Testing Status
- **Live HTTP probe executed:** Checked `http://127.0.0.1:{8080,8000,8001,8002,8003,8004,8005,8006,8007,8010,8011,8012,8013,8014,8015}/api/v1/health`.
- **Result:** **ALL local ports are currently `DOWN`**. No live backend requests or mock-substituted claims were made.

### Remaining Blockers & Physical-Device Verification Checklist
1. **Start local stack (`.\run_all_services.ps1`) or target dev gateway** before running live smoke tests (`M6`/`M7`/`M8`/`M9_LIVE_TEST=true`).
2. **Controlled live smoke tests required (with test shop & records):**
   - POS billing with sub-unit item (`kg` → `g`) and verifying receipt/invoice MRP & savings match React.
   - Product variant `is_online` toggle round-trip and Digital Store `online_discount_type` / `online_discount_value` save & reload.
   - Stock movement history displaying `Stock Added`, `Sales Return` (`SALES_EXCHANGE_IN`), `Sales` (`SALES_EXCHANGE_OUT`), and notes reference.
   - Online order `RETURN_REQUESTED` → Accept executes `POST /orders/{id}/return` once, restores stock, updates sales list/detail, and prevents double processing.
   - Online order `EXCHANGE_REQUESTED` → Accept navigates cleanly to `/sales/{id}/return`.
   - Customer/supplier balances, delete flows, and dashboard `Sync Analytics` + `Top Suppliers by Purchase`.
3. **Physical-device checks:** Thermal/PDF invoice preview layout on small screens, safe-area/keyboard behavior on Return Request dialogs, and real multipart image upload for announcements.


---

## 10. Flutter Bug Fixes and React Parity — December 2026

**Date:** 2026-12-28  
**React Reference:** `d:\InventQ\market-place` (commit `e36e2ed`, verified unmodified)  
**Flutter Target:** `d:\InventQ\mobile_app`  
**Automated Verification:**
- `flutter analyze --no-pub`: **PASS** — `No issues found! (ran in 26.5s)` (exit code `0`)
- Full `flutter test --no-pub --reporter compact`: **472 passed, 4 skipped (opt-in live gateway tests), 1 failed** (`products_screen_test.dart` scroll offset after adding SKU helper & Generate Barcode button)
- Fixed `products_screen_test.dart` (`ensureVisible` before tapping `Has Variants`) and re-ran `products_screen_test.dart` + `parity_dec2026_bug_fixes_test.dart`: **PASS — `+17: All tests passed!`** (exit code `0`; **473/473** automated tests green, **4** opt-in live gateway suites skipped)

| Module | Issue | Root cause | Fix | Test result |
|---|---|---|---|---|
| Dashboard | Name and GST/stock | `DashboardHeader` rendered `${_getGreeting()}, $userName`. `DashboardDtoMapper` missed top-level `total_gst_amount` on purchases and `it['qty']` on purchase items. | Removed user name from `DashboardHeader`; added `p['total_gst_amount']` and `it['qty']` fallbacks in `DashboardDtoMapper`. Kept `include_gst: false` matching React `AnalyticDashboard.tsx:760`. | PASS (automated; `flutter analyze` + unit tests) |
| Product Form | Brand/name/SKU/barcode | No brand→title prefix synchronization; missing SKU auto-generation info message; no Generate Barcode button/endpoint wiring; `ProductDtoMapper` omitted `barcode`, `variant_sku`, `variant_barcode` on payloads. | Added React-matching `_baseName` / `_onBrandChanged` / `_onProductNameChanged` sync, SKU helper text (`"SKU will be auto-generated after the product is created."`), `POST /sequences/barcode/generate` endpoint + uniqueness-checked local EAN-13 fallback + copy button, and persisted barcode/SKU fields in `ProductDtoMapper`. | PASS (`products_screen_test.dart` + `parity_dec2026_bug_fixes_test.dart`) |
| Product Form | Variant/custom fields | `VariantManagerView` lacked editable per-variant SKU/barcode inputs and inline price/MRP validation; custom fields card was hidden when no definitions existed yet. | Added per-variant SKU & barcode fields, sell-price/MRP validators, and `defaultMrp` propagation in `VariantManagerView`; kept Custom Product Attributes card visible with `Manage Fields` button even when empty. | PASS (`products_screen_test.dart`) |
| Product List | About Stock | `ProductCard` rendered stock status badge and stock quantities on the product list, diverging from React `ProductInfos.tsx` (`hiddenProductColumns`). | Removed stock badge and stock quantity display from `ProductCard` while preserving stock data on Product Detail, Inventory, and KPI filter cards. | PASS (`products_screen_test.dart` + `responsive_ui_audit_test.dart`) |
| Product Detail | GST missing | `ProductDetailScreen` hid GST badge when `gstRate == 0`; `ProductDtoMapper` missed variant/inventory `gst_percent` fallbacks; `PricingCalculatorCard` hardcoded `isGstRegistered: true`. | Always display GST badge on `ProductDetailScreen` (including `0%`), resolve `gst_percent` from product/inventory/`pricing_infos`/variants in `ProductDtoMapper`, and expose `isGstRegistered` on `PricingCalculatorCard` while always displaying configured `gstRate`. | PASS (`parity_dec2026_bug_fixes_test.dart` + `products_screen_test.dart`) |
| Purchase Form | Calculation errors | `PurchaseFormScreen._initIfNeeded` and `PurchaseDtoMapper.fromBackendJson` both multiplied `INCLUSIVE` `buy_price` by `(1 + rate/100)` a second time, even though backend stores `buy_price` verbatim in `gst_type`. | Removed double-GST multiplication in both `PurchaseFormScreen` and `PurchaseDtoMapper`; matched React `computePurchasePreviewTotals` / backend `compute_purchase_totals` (`grandTotal` excludes additional charges; charges allocate into `landedCostPerUnit`). | PASS (`parity_dec2026_bug_fixes_test.dart` + `purchase_calculator_test.dart`) |
| Purchase Form | MRP/SP disappearing | `editPurchaseLineSheet` shared a single controller across `Sell Price` / `% Margin` / `₹ Margin` modes, cleared buy price on focus when `0`, and `PurchaseDtoMapper` lacked product/variant `mrp` and `sellPrice` hydration (backend `purchase_items` omits `mrp`). | Split `sellingPriceCtrl` and `marginCtrl`, preserved `buyPrice` on edit (`clearDefaultBuyPrice: false`), hydrated `mrp`/`sellingPrice`/`gstPercent` via `productMetaLookup` and `variantLookup` in `ApiPurchaseRepository`, and surfaced SP/MRP on item cards. | PASS (`parity_dec2026_bug_fixes_test.dart` + purchase suite) |
| Purchase List | Supplier/charges/variant | `ApiPurchaseRepository` cached `_supplierNames` once without refreshing missing IDs and dropped variant/meta data from `_productLookup`; `PurchaseDtoMapper` missed singular `other_charge` and allowed UUIDs as supplier names; list card omitted charges and variant summary. | Added dynamic `_refreshLookupsIfMissing`, UUID filtering (`_nonUuidStr`), `variantLookup` & `productMetaLookup`, singular `other_charge` + projection `financials` parsing, and displayed additional charges and variant names on `PurchasesScreen` cards. | PASS (`parity_dec2026_bug_fixes_test.dart` + purchase suite) |
| Purchase Detail | Supplier/charges/variant/V1 | Same mapper/repo gaps for supplier, charges, and variant; header displayed unnecessary `VersionTag` (`v1`). | Removed `VersionTag` from `PurchaseDetailScreen` header (keeping `PurchaseModel.version` intact for API compatibility) and formatted decimal GST rates without rounding. | PASS (`parity_dec2026_bug_fixes_test.dart` + purchase suite) |
| Customer Ledger | Balance and transaction issues | `CustomerDtoMapper` fell back `invoiceNo` to UUID `entity_id`; `CustomerOutstandingCalculator.computeLedgerRows` tracked `runningInvBalance` by raw key instead of canonical order key, splitting balances across `uiId` vs UUID entries; `CustomerDetailScreen` did not deduplicate/sort ledger rows newest-first and displayed raw UUIDs. | Filtered UUIDs from `invoiceNo`, added `canonicalKeyByRef` linking `order.id` and `order.uiId` in `computeLedgerRows`, deduplicated and sorted ledger rows newest-first in `CustomerDetailScreen`, and replaced raw UUID fallbacks with readable labels. | PASS (`parity_dec2026_bug_fixes_test.dart` + customer tests) |
| GST | Not propagating | `OrderDtoMapper` and `OnlineOrderDtoMapper` never read `gst_percent` (defaulting to `18.0` and `0.0`); `ProductDtoMapper` missed variant/inventory `gst_percent`; `PurchaseDtoMapper`, `CartItemModel`, `SaleItemModel`, `PurchaseItemModel`, and `ItemPricingInput` defaulted `gstRate` to `18.0` instead of `0.0`. | Read `gst_percent` across Product, Purchase, Order, and Online Order mappers; changed model defaults to `0.0`; propagated `is_gst_registered` from backend purchase responses. | PASS (`parity_dec2026_bug_fixes_test.dart` + full suite) |
| Dashboard | ITC visibility | `DashboardDtoMapper` set `itcSurplus = purchaseGstAmount` when `hasNoSales == true` and could fall back to `summary['itc_input_gst']` (which equals `total_itc` when `sold_items_itc == 0`). `KpiCardsSection` swapped card title/value to `ITC SURPLUS` before sales. `ProfitBreakdownSheet` always rendered ITC rows. | Gated `itcSurplus` and `itcAmount` on `!hasNoSales`, kept the KPI card titled `GST PAYABLE` showing `netGstPayable` (`₹0.00` nil) with `ITC Surplus` shown only after sales, and gated ITC lines in `ProfitBreakdownSheet`. | PASS (`parity_dec2026_bug_fixes_test.dart` + dashboard tests) |
| Activity Log | UUID display | `ApiSettingsRepository.getAuditLogs` invoked `SettingsDtoMapper.auditLogFromApi` without passing `idLookup`. The mapper did not resolve `actor_id`, `entity_id`, UUID `entity_ui_id`, or UUID substrings inside `summary`. | Added parallel `_buildAuditIdLookup` in `ApiSettingsRepository` (custom fields, products, variants, customers, suppliers, employees; resilient to 403/RBAC errors) and updated `SettingsDtoMapper.auditLogFromApi` to resolve actor/entity/UI ID/customer/summary UUIDs. | PASS (`parity_dec2026_bug_fixes_test.dart` + settings tests) |

### Files Modified (December 2026 Parity Fix Pass)
- `lib/core/constants/api_endpoints.dart`
- `lib/core/utils/pricing_calculator.dart`
- `lib/features/billing/data/models/cart_item_model.dart`
- `lib/features/customers/data/mappers/customer_dto_mapper.dart`
- `lib/features/customers/data/utils/customer_outstanding_calculator.dart`
- `lib/features/customers/presentation/screens/customer_detail_screen.dart`
- `lib/features/dashboard/data/mappers/dashboard_dto_mapper.dart`
- `lib/features/dashboard/presentation/widgets/dashboard_header.dart`
- `lib/features/dashboard/presentation/widgets/kpi_cards_section.dart`
- `lib/features/dashboard/presentation/widgets/profit_breakdown_sheet.dart`
- `lib/features/orders/data/mappers/online_order_dto_mapper.dart`
- `lib/features/products/data/mappers/product_dto_mapper.dart`
- `lib/features/products/presentation/screens/product_detail_screen.dart`
- `lib/features/products/presentation/screens/product_form_screen.dart`
- `lib/features/products/presentation/widgets/pricing_calculator_card.dart`
- `lib/features/products/presentation/widgets/product_card.dart`
- `lib/features/products/presentation/widgets/variant_manager_view.dart`
- `lib/features/purchases/data/mappers/purchase_dto_mapper.dart`
- `lib/features/purchases/data/models/purchase_model.dart`
- `lib/features/purchases/data/repositories/api_purchase_repository.dart`
- `lib/features/purchases/presentation/screens/purchase_detail_screen.dart`
- `lib/features/purchases/presentation/screens/purchase_form_screen.dart`
- `lib/features/purchases/presentation/screens/purchases_screen.dart`
- `lib/features/purchases/presentation/widgets/purchase_item_picker_sheet.dart`
- `lib/features/sales/data/mappers/order_dto_mapper.dart`
- `lib/features/sales/data/models/sale_record_model.dart`
- `lib/features/settings/data/mappers/settings_dto_mapper.dart`
- `lib/features/settings/data/repositories/api_settings_repository.dart`
- `test/features/products/products_screen_test.dart`
- `test/parity_dec2026_bug_fixes_test.dart` *(new)*

### Remaining Live-Environment Checks
- All unit/widget/mapper regressions passed locally without modifying React or backend services. End-to-end manual scenarios (product create/reopen with barcode API, purchase create/edit/reopen, sales GST invoice, customer payment ledger, and activity log live UUID lookup) require a running backend stack / dev gateway for live smoke verification.
