# INVENTQ — React to Flutter Full Parity Migration Report (`e36e2ed` → `8811386`)

**Date:** 2026-12-30  
**React Source Repository:** `D:\InventQ\market-place`  
**React Commit Range:** `e36e2ed` → `8811386` (3 commits: `ebaba24`, `53a08b2`, `8811386` — 31 files, +1365 / -656 lines)  
**Flutter Target Repository:** `D:\InventQ\mobile_app`  
**Backend Safety:** No backend files, schemas, or mock/environment flags (`APP_ENV=prod`, `USE_MOCK_DATA=false`) were modified.

---

## 1. Executive Summary

All 31 changed React files between `e36e2ed` and `8811386` were audited via `git diff`, cross-checked against both the existing Flutter codebase (including prior uncommitted `e36e2ed` parity work) and the live FastAPI backend contracts (`inventq-order-service`, `inventq-purchase-service`, `inventq-product-service`). Every applicable business rule, API integration, calculation fix, validation rule, and UI/UX workflow has been migrated cleanly into Flutter while preserving the existing green-and-gold design system and mobile architecture.

---

## 2. React Changes Audited (31 Files)

| # | React File | Summary of Change |
|---|---|---|
| 1 | `src/context/ApiContext.tsx` | Disabled in-memory GET cache (always fetch fresh from backend); guarded request dedupe when `AbortSignal` is provided; clamped `inflightRef` >= 0. |
| 2 | `src/services/api/order.ts` | Added `rejectReturnRequest` (`POST /orders/{id}/return-request/reject?shop_id=...`); enabled `REJECTED` tab reading `returns-exchanges`. |
| 3 | `src/services/api/phase7Mappers.ts` | Preserved `returns_exchanges` on mapped orders; mapped `RETURN_REJECTED`/`REJECTED` status; preserved `gst_percent`, `gst_amount`, `taxable_amount`, `unit` on return request items; passed `total_sales_returns_amount`, `returned_profit`, `fully_returned_orders`, `partially_returned_orders`, `payment_breakdown` in analytics mapper. |
| 4 | `src/services/api/shop.ts` | Expanded `extractShopGstInfo` fallback chain to `business_settings.gst` and `digital_store`. |
| 5 | `src/services/api/stockMovements.ts` | Added optional `batch_name?: string | null` to `adjustStock`. |
| 6 | `src/features/order/components/OrdersDetailView.tsx` | Changed accepted banner/CTA to Exchange-only (`Go to Sales Exchange`). |
| 7 | `src/features/order/components/ReturnRequestCard.tsx` | Changed accepted CTA to Exchange-only (`Go to Sales Exchange`). |
| 8 | `src/features/order/components/ReturnRequestDetailDrawer.tsx` | Accepting `RETURN` directly invokes `orderApi.processReturn`; `EXCHANGE` navigates to Sales Exchange; removed manual execution banner; rendered GST split (`Base + GST`). |
| 9 | `src/features/order/pages/Order.tsx` | Removed raw delivery OTP from status-update toast. |
| 10 | `src/features/order/pages/ReturnRequestsPage.tsx` | Enabled Reject button invoking `orderApi.rejectReturnRequest`; removed post-acceptance guidance modal and `Sales Return` button for non-exchange accepted rows. |
| 11 | `src/features/order/utils/orderDetailParser.ts` | Checked `i.gst_percent` and `i.gst_rate` before `i.gstRate`. |
| 12 | `src/features/dashboard/pages/AnalyticDashboard.tsx` | Fallback exchange extraction from `returns_exchanges`; excluded `EXCHANGED` from refund>=total full-return check; preferred backend `fully_returned_orders`, `partially_returned_orders`, and `payment_breakdown`; removed standalone Exchanges UI tiles. |
| 13 | `src/features/sales/pages/SalesPage.tsx` | Renamed `"Returns & Exchanges"` KPI card to `"Returns"` with subValue `"Returned orders"`. |
| 14 | `src/features/sales/components/ReturnOrderFlow.tsx` | Kept `canReturn` true during completion step / submitting. |
| 15 | `src/features/product/components/VariantManager.tsx` | Added `Active` toggle (when editing; hidden when tracked & stock <= 0; blocks deactivate when stock > 0) and updated `Visible Online` toggle switch. |
| 16 | `src/features/product/pages/ProductDetail.tsx` | Redesigned Update Stock modal (variant/batch selector + increase/decrease delta + preview + guard) for both `isLimitedUntracked` and active tracked non-serial products; added direct image upload (max 3); added variant Active/Online toggles; filtered purchase movement `after_qty` to `PURCHASE`/`PURCHASE_IN`/`PURCHASE_UPDATE`; updated delete wording. |
| 17 | `src/features/product/pages/ProductForm.tsx` | Removed explicit Unlimited/Limited toggle — derived from whether stock qty is entered; optional stock qty; conditional reorder point; preserved/sent variant `is_active`. |
| 18 | `src/features/product/pages/ProductInfos.tsx` | Delete dialog wording updated to permanent delete (removed "90 days"). |
| 19 | `src/features/digitalstore/pages/StoreProductManagement.tsx` | Parsed `discount_type`/`discount_value`; parent `visibleOnApp` true when any variant is online; added Variant/Batch Online Visibility Selector modal sending `variants: [{id, is_online, online_batches}]` or `{is_online, online_batches}`. |
| 20 | `src/features/inventory/components/StockTree.tsx` | Added MRP column, `computeBuySellSplit` for buy price & GST-registered margin, and variant Active/Online toggles. |
| 21 | `src/features/inventory/pages/Inventory.tsx` | Delete dialog wording updated (removed "90 days"). |
| 22 | `src/features/purchase/pages/PurchaseDetail.tsx` | Backend `grand_total` is net: `netAmount = effectiveGrandTotal`, `originalAmount = effectiveGrandTotal + totalReturn`; inclusive/exclusive return GST calc with inline `base + GST (Incl./Excl.)`; filtered purchase movement `after_qty` to `PURCHASE`/`PURCHASE_IN`/`PURCHASE_UPDATE`. |
| 23 | `src/features/purchase/pages/PurchaseForm.tsx` | Added explicit `quantity > 0` and `sellingPrice > 0` validations; removed cost fallback for `offline_sell_price`. |
| 24 | `src/features/purchase/pages/PurchaseHistory.tsx` | Derived `paymentMethod` from `payment_histories`/`paymentsList` when top-level is missing or `NONE`; fixed `originalAmount = total + totalReturn`. |
| 25 | `src/features/customer/pages/CustomerBalanceSummary.tsx` | Delete dialog wording updated (removed "90 days"). |
| 26 | `src/features/customer/pages/CustomerList.tsx` | Delete dialog wording updated (removed "90 days"). |
| 27 | `src/features/customer/pages/Customerdetail.tsx` | Always styled Outstanding Balance in rose/error; showed City, State, Country, Zip Code with flat field fallbacks; delete copy updated. |
| 28 | `src/features/employee/pages/Employee.tsx` | Delete dialog wording updated (removed "90 days"). |
| 29 | `src/features/employee/pages/EmployeeDetail.tsx` | Delete dialog wording updated (removed "90 days"). |
| 30 | `src/features/supplier/pages/Supplier.tsx` | Delete dialog wording updated (removed "90 days"). |
| 31 | `src/features/supplier/pages/SupplierDetail.tsx` | Filtered purchase movement `after_qty` to `PURCHASE`/`PURCHASE_IN`/`PURCHASE_UPDATE`; always styled Outstanding Balance in rose/error; delete copy updated. |

---

## 3. Flutter Files Modified & Added

### Core & Auth
- `lib/core/constants/api_endpoints.dart` — added `orderReturnRequestReject(orderId)`.
- `lib/features/auth/data/models/shop_model.dart` — expanded GST extraction to `business_settings.gst` and `digital_store`.

### Orders & Return Requests
- `lib/features/orders/data/models/return_request_model.dart` — added `gstPercent`, `gstAmount`, `taxableAmount`, `effectiveTaxableAmount`.
- `lib/features/orders/data/repositories/api_order_repository.dart` — implemented `REJECTED` return request fetching (`RETURN_REJECTED`/`REJECTED`), `POST /orders/{id}/return-request/reject`, remaining qty calculation, and GST field mapping.
- `lib/features/orders/presentation/widgets/return_request_card.dart` — restricted accepted banner/button to Exchange requests (`Go to Sales Exchange`).
- `lib/features/orders/presentation/screens/return_request_detail_screen.dart` — rendered per-item GST split (`Base + GST`).
- `lib/features/orders/presentation/screens/order_detail_screen.dart` — restricted accepted CTA to Exchange requests (`Go to Sales Exchange`).

### Dashboard & Sales
- `lib/features/dashboard/data/mappers/dashboard_dto_mapper.dart` — `returns_exchanges` fallback, `EXCHANGED` excluded from full-return heuristic, backend summary fields (`total_sales_returns_amount`, `returned_profit`, `fully_returned_orders`, `partially_returned_orders`), and backend `payment_breakdown` precedence.
- `lib/features/dashboard/presentation/widgets/profitability_quick_stats_card.dart` — removed standalone Exchanges quick-stat tile.
- `lib/features/sales/presentation/widgets/sales_kpi_carousel.dart` — renamed `"Returns & Exchanges"` to `"Returns"` with subtitle `"Returned orders"`.

### Products & Variants
- `lib/features/products/data/models/product_model.dart` — added `onlineBatches` and variant `batches` + serialization.
- `lib/features/products/data/mappers/product_dto_mapper.dart` — derived parent `visibleOnline` when any variant is online, parsed `online_batches`/variant batches, included variant `is_active` on update when `!trackStock || stock > 0`.
- `lib/features/products/presentation/screens/product_form_screen.dart` — removed explicit Unlimited/Limited toggle, derived mode from stock qty entry, conditional reorder point, always showed opening stock on variants when untracked.
- `lib/features/products/presentation/widgets/variant_manager_view.dart` — added `Active` switch on existing variants (with stock > 0 deactivation guard) and hid online switch when tracked & stock <= 0.
- `lib/features/products/presentation/screens/product_detail_screen.dart` — redesigned Update Stock dialog (variant/batch selectors, `+ Increase` / `− Decrease` delta mode, live preview, decrease guard, tracked & untracked support), direct image upload (up to 3 photos via `image_picker`), and responsive `Wrap`-based variant `Active`/`Online` toggles.

### Digital Store
- `lib/features/digital_store/data/repositories/digital_store_repository.dart` — added `updateProductOnlineSelection`.
- `lib/features/digital_store/data/repositories/api_digital_store_repository.dart` — implemented `updateProductOnlineSelection` PATCHing `variants: [{id, is_online, online_batches}]` or `{is_online, online_batches}`; fixed `use_null_aware_elements` lints.
- `lib/features/digital_store/presentation/widgets/store_products_tab.dart` — added Variant/Batch Online Visibility Selector bottom sheet when toggling products with variants or batches.

### Inventory
- `lib/features/inventory/data/repositories/api_inventory_repository.dart` — forwarded `batch_name` on `POST /stock-movements/adjust`.
- `lib/features/inventory/presentation/widgets/variant_stock_row.dart` — displayed MRP on variant stock rows when available.

### Purchases
- `lib/features/purchases/data/models/purchase_model.dart` — fixed double-subtraction bug: `effectiveNetTotal = grandTotal`, `originalGrandTotal = grandTotal + totalReturnAmount` (verified against `inventq-purchase-service/app/services/purchase_service.py:763`).
- `lib/features/purchases/data/mappers/purchase_dto_mapper.dart` — fixed `paymentMethod` fallback skipping `NONE` and aligned net total with backend `grand_total`.
- `lib/features/purchases/presentation/screens/purchase_detail_screen.dart` — updated `Original Invoice` to `po.originalGrandTotal` and added inline Return Value + GST split (`Incl.`/`Excl.`).
- `lib/features/purchases/presentation/screens/purchase_form_screen.dart` — added `quantity > 0` and `sellingPrice > 0` validation before non-draft submit.

### Customers & Suppliers
- `lib/features/customers/presentation/screens/customer_detail_screen.dart` — always styled Outstanding Balance with `AppColors.error` (address fields City/State/Country/Zip were already present).
- `lib/features/suppliers/presentation/screens/supplier_detail_screen.dart` — always styled Payable Due / Outstanding Balance with `AppColors.error`.

### Tests Added / Updated
- `test/parity_8811386_test.dart` (new) — 8 unit tests covering endpoints, shop GST fallbacks, return request GST fields, product/variant online visibility, variant `is_active` payload rules, purchase net/original totals & payment method fallback, dashboard `returns_exchanges` & backend summary precedence, and `EXCHANGED` full-return exclusion.
- `test/features/orders/api_order_repository_test.dart` — added test asserting `REJECTED` posts to `/orders/{id}/return-request/reject` with `shop_id` and `reason`.
- `test/features/products/products_screen_test.dart` — adjusted scroll offset after adding compact variant toggles at 360x800.

---

## 4. Feature-by-Feature Parity Status

| Module / Feature | Status | Verification Notes |
|---|---|---|
| Orders API & Return Request Rejection | PASS | Backend route verified at `inventq-order-service/app/api/v1/orders.py:268`; unit tests pass. |
| Return Request GST Breakdown | PASS | Model, mapper, and detail screen updated; serialization tests pass. |
| Order Detail / Card Exchange-Only CTA | PASS | Restricted to `EXCHANGE` accepted requests; widget tests pass. |
| ApiContext (No Stale GET Cache) | PASS | Flutter `ApiClient` (Dio) performs live GETs without in-memory caching. |
| Shop GST Extraction Fallback | PASS | Unit tests pass for `business_settings.gst` and `digital_store`. |
| Dashboard Analytics Mapping | PASS | Unit & widget tests pass; standalone Exchanges tile removed. |
| Sales KPI Label Parity | PASS | Renamed to `Returns` / `Returned orders`. |
| Product Form Non-Tracked Mode | PASS | Toggle removed; mode derived from stock qty; widget tests pass. |
| Product Detail Update Stock Modal | PARTIAL | Code & widget tests pass; live backend `delta_qty` + `batch_name` adjustment needs manual device verification. |
| Product Detail Direct Image Upload | PARTIAL | Code implemented via `image_picker` (max 3); physical camera/gallery upload needs manual device verification. |
| Variant Active & Online Toggles | PASS | Responsive 360x800 test passes with zero overflows; payload unit test passes. |
| Digital Store Variant/Batch Selector | PARTIAL | Bottom sheet & API PATCH implemented; live multi-variant/batch toggle needs manual device verification. |
| Inventory `batch_name` & Variant MRP | PASS | `batch_name` forwarded to `/stock-movements/adjust`; MRP shown on `VariantStockRow`. |
| Purchase Net/Original & Return GST | PASS | Verified against backend `purchase_service.py:763`; unit tests pass. |
| Purchase Form Validation | PASS | Enforces `quantity > 0` and `sellingPrice > 0` on non-draft submit. |
| Purchase Payment Method Fallback | PASS | Skips `NONE` and reads `payment_histories`; unit test passes. |
| Customer & Supplier Outstanding & Delete Copy | PASS | Always error/rose styled; Flutter already lacked the outdated "90 days" copy. |

---

## 5. Final Verification Results (Post-Audit & Regressions Fixed)

### Additional Edge-Case Regressions Found & Fixed
1. **Digital Store Single-Item Bulk Toggle (`store_products_tab.dart`)**: When Bulk Selection contains exactly 1 product that has variants or batches, `_runBulkToggle` now opens the Variant/Batch Online Visibility Selector bottom sheet (matching React `StoreProductManagement.tsx:1305`) instead of toggling blindly.
2. **Product Form Sold-Out `LIMITED` Preservation (`product_form_screen.dart`)**: Added `_wasLimitedNonTracked` so editing an existing `LIMITED` variant product whose stock is `0` preserves `not_tracked_type = 'LIMITED'` instead of silently flipping back to `'UNLIMITED'`.
3. **Purchase Return GST Inclusive/Exclusive Fallback (`purchase_dto_mapper.dart`)**: Updated `purchaseReturnFromBackendJson` to accept `gstMode` and compute inclusive/exclusive GST when `gst_amount` is omitted and `gst_percent > 0` (matching React `PurchaseDetail.tsx:1770`). Added unit test coverage in `test/parity_8811386_test.dart`.

### Automated Checks (Complete Suite)
- **Complete Flutter Test Suite** (`flutter test --exclude-tags live`):
  - **Result:** PASS (`01:44 +486 ~5: All tests passed!`)
  - **Passed:** `486`
  - **Failed:** `0`
  - **Skipped:** `5` — all 5 are opt-in live-gateway test files gated by `--dart-define` flags (not executed in this session):
    - `test/live_reg_20261228_test.dart` (`LIVE_REG_TEST`)
    - `test/m6_live_gateway_test.dart` (`M6_LIVE_TEST`)
    - `test/m7_live_gateway_test.dart` (`M7_LIVE_TEST`)
    - `test/m8_live_gateway_test.dart` (`M8_LIVE_TEST`)
    - `test/m9_live_ui_test.dart` (`M9_LIVE_UI_TEST`)
- **Static Analyzer** (`flutter analyze`):
  - **Result:** PASS (`No issues found! (ran in 19.8s)`) — **0 errors, 0 warnings, 0 infos**.
- **Environment & Mock Safety Audit:**
  - `git diff --stat lib/core/config/` is empty — production gateway URL (`https://gateway.inventq.in/api/v1` for `APP_ENV=prod`), `USE_MOCK_DATA=false` live switching, and `AppConfig` remain untouched.
  - No mock responses or fake success handlers were added to live repositories.
- **Responsive Small-Screen Verification:**
  - Covered by automated widget tests including `ProductDetailScreen` at `360×800`, `DigitalStoreScreen` at `360×820`, `RevenueTrendChartCard` across target widths, and `test/responsive_ui_audit_test.dart` (all passing with zero `RenderFlex` overflow exceptions).

### Live API Verification Status
- **NOT EXECUTED** against a running live gateway in this session (no live backend server/credentials run; the 5 live-gateway tests remained skipped).
- Backend API routes and business rules **were verified directly against backend source code** (read-only):
  - `POST /orders/{order_id}/return-request/reject` (`inventq-order-service/app/api/v1/orders.py:268`)
  - `PATCH /products/{id}` variant `online_batches` / `is_online` / `is_active` (`inventq-product-service/app/services/product_service.py:826`)
  - `purchase_service.py:763` confirming `grand_total` is stored net after returns
  - `inventq-order-service/app/services/order_service.py:1255` and `inventq-notification-service/app/services/notification_service.py:349` for delivery OTP lifecycle.

---

## 6. Delivery OTP Behavior Investigation (No Code Changed)

| Layer | Current Behavior |
|---|---|
| **Backend (`inventq-order-service/app/services/order_service.py:1255-1262`)** | Generates a 6-digit `delivery_otp` on transition to `OUT_FOR_DELIVERY`, returns it in the PATCH response (`include_otp=True`), emits `order.status_updated` containing `delivery_otp`, and **strictly requires** the matching OTP to mark `DELIVERED`. |
| **Notifications (`inventq-notification-service/app/services/notification_service.py:349-355`)** | Formats `"Order {label} is out for delivery. Delivery OTP: {otp}."` when handling `order.status_updated`. |
| **Customer App (`digital_app/lib`)** | Contains **no** references to `delivery_otp` or `delivery_code` (relies solely on notification text if delivered to customer). |
| **React Admin (`market-place` `8811386`)** | Removed `delivery_otp` from the transient toast on `OUT_FOR_DELIVERY` (only shows status updated); still requires OTP entry to mark `DELIVERED`. |
| **Flutter Admin (`mobile_app`, `order_status_ui.dart`)** | Shows a modal dialog `"Delivery verification code"` displaying the OTP to the merchant (`"Share this single-use code with the recipient. It expires in 24 hours."`). |

**Exact Impact:**
- **If kept (current Flutter behavior):** Merchants can read the OTP and share it verbally/via WhatsApp with riders or customers if push/SMS notifications are delayed or unavailable; however, it reduces OTP security if merchants are not supposed to see the customer's confirmation code.
- **If removed (matching React `8811386`):** Improves OTP integrity because only the customer notification contains the code; however, because `digital_app` has no order-detail OTP display field, any failed/missed notification would block the merchant from marking the order `DELIVERED` without backend lookup.
- **Action Taken:** Intentionally **not modified** pending product decision on whether merchants should continue seeing the OTP on dispatch.

---

## 7. Manual Device Testing Checklist & Remaining Blockers

### Manual Testing Checklist (Live Gateway Required)
1. **Product Detail `Update Stock`:** Test `+ Increase` / `− Decrease` delta adjustment on simple, variant, and batch-tracked products; verify `POST /stock-movements/adjust` with `batch_name` persists correctly on the deployed service.
2. **Product Detail Direct Image Upload:** Upload 1–3 photos from camera/gallery on Android/iOS; verify `X / 3` counter updates and 4th image is blocked.
3. **Product Form Non-Tracked Mode:** Create and edit an untracked simple product (empty qty = Unlimited, numeric qty = Limited) and an untracked variant product sold down to `0` (verify `LIMITED` persists).
4. **Digital Store Variant/Batch Visibility Selector:** Toggle single and bulk-selected (1 item) multi-variant and batch-tracked products; verify storefront reflects only selected variants/batches.
5. **Return Request Reject End-to-End:** Reject a live pending `RETURN_REQUESTED` online order and verify it appears under the `Rejected` filter tab with reason preserved.
6. **Purchase Return GST Split:** Record/open an inclusive and exclusive GST purchase return and verify `Original Invoice`, `Returned Amount`, `Net Invoice Total`, and inline `base + GST (Incl./Excl.)` match React `8811386`.
7. **Live Gateway Test Suite:** Run the 5 skipped live tests against staging/dev gateway:
   - `flutter test test/live_reg_20261228_test.dart --dart-define=APP_ENV=local --dart-define=USE_MOCK_DATA=false --dart-define=LIVE_REG_TEST=true` (and equivalent flags for M6–M9).

### Remaining Blockers / Open Decisions
- **Decision Required:** Confirm whether Flutter `order_status_ui.dart` should keep or remove the merchant delivery OTP dialog on `OUT_FOR_DELIVERY`.
- **External Dependency:** Live gateway verification was not performed in this offline verification session; manual QA against the live staging/production gateway is required before release sign-off.
