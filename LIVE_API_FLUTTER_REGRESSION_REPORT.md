# InventQ — Live API & Flutter Device Regression Report

**Date:** 2026-12-28  
**Final Status:** **`FAILED`** *(Critical financial calculation defects discovered live in Scenarios 3, 4, and 5 — do NOT ship to production until fixed and re-verified)*  
**React Reference:** `D:\InventQ\market-place` (commit `e36e2ed`, unmodified)  
**Flutter Application:** `D:\InventQ\mobile_app`  
**Backend Stack Executed:** Local isolated stack via `.\run_all_services.ps1 -SkipFrontend -KeepAlive` (`16/16` services `HTTP 200`, `http://127.0.0.1:8080/api/v1`)  
**DB / Environment Isolation Verified:** All 16 `.env` files confirmed `APP_ENV=development`, local PostgreSQL `127.0.0.1:5433`, local Redis `127.0.0.1:6380`, local Elasticsearch `127.0.0.1:9200` (separate from production and `dev.gateway.inventq.in`). Zero existing records modified/deleted.  
**Disposable Test Shop:** `Shop LIVE-REG-20261228-1798475049472` (`32f04045-5219-4172-87c2-f1a6f3bc08e7`, GST Registered: `29ABCDE1234F1Z5`)  
**Sanitized Evidence Log:** [live_reg_20261228_evidence.json](file:///d:/InventQ/mobile_app/build/live_reg_20261228_evidence.json) *(test-only `Dio` interceptor; production `ApiClient` untouched; tokens/passwords/emails/phones/GSTIN redacted)*  
**Live Harness:** [live_reg_20261228_test.dart](file:///d:/InventQ/mobile_app/test/live_reg_20261228_test.dart) & [live_reg_20261228_workflow_test.dart](file:///d:/InventQ/mobile_app/integration_test/live_reg_20261228_workflow_test.dart)

---

## 1. Executive Summary

| Verification Layer | Status | Evidence / Result |
|---|---|---|
| Existing automated tests (previously run) | **PASS** | `473/473` passing (`4` opt-in live tests skipped). |
| Flutter static analysis (previously run) | **PASS** | `flutter analyze --no-pub` → `No issues found!`. |
| Hosted dev gateway read-only device checks (`39c2f769`, `D-Coffe`) | **PARTIAL PASS** | `LIVE-UI-01` (Dashboard greeting without username), `LIVE-UI-02` (Product Card without stock badge/qty), `LIVE-UI-03` (SKU helper text). |
| **Live S1 — Product & GST (local stack)** | **PASS** | Brand, name, 18% GST, MRP `250`, variant `250g`, auto SKU `INV-INV-250-29J`, generated EAN-13 barcodes persisted across reopen. |
| **Live S2 — Purchase, Charges & Edit (local stack)** | **PASS** | Exact match to the paisa: subtotal `623.73`, GST `112.27`, grand total `736.00`, transport `50.00`, other `25.00`, landed cost `112.03`/`94.94`, supplier name resolved (not UUID), variant `250g`, MRP `250`/SP `200`/buy `118` preserved after edit, no `v1` tag in UI. |
| **Live S3 — Sales & GST (local stack)** | **FAIL** | **Critical Flutter mapper defect:** `items[0]` parsed `gst_percent: 18.0`, `taxable: 169.49`, `gst: 30.51`, **but `SaleRecordModel.calculationInfos` returned `totalTaxable: 200.0`, `totalGst: 0.0`**. |
| **Live S4 — Customer Payment Ledger (local stack)** | **FAIL** | **Critical Flutter ledger defect:** Outstanding balances (`200.0 → 100.0`) and dedup (`2` entries, no UUIDs) passed, **but `CustomerOutstandingCalculator.computeLedgerRows` double-subtracted the `₹100` payment, displaying running due `100.0` (initial) and `0.0` (after `₹100` payment) instead of `200.0` and `100.0`**. |
| **Live S5 — Dashboard Stock, GST & ITC (local stack)** | **FAIL** | **Critical backend analytics defect:** Stock (`7` bought, `5` remaining, `2` products), revenue (`338.98`), and output GST (`61.02`) matched, **but `inventq-analytics-service` returned `total_procurement_itc: 0.0`, `sold_items_itc: 0.0`, `itc_input_gst: 0.0`, `total_purchase_taxable: 736.0`, `net_gst_payable: 61.02` (missing `₹36.00` ITC), `total_landed_cost: 260.06` (incl. GST instead of `224.06`), and `total_received_amount: 200.0` (missing `₹100` cleared payment)**. |
| **Live S6 — Activity Logs (local stack)** | **PASS** | `13` audit events returned; all sampled entries resolved readable names (`ORD-1`, `ORD-2`, `PUR-1`, `CUST-AB4683`, `Buyer LIVE-REG-...`, `INV-...`) with zero raw UUIDs. |
| Device-level MIUI `INJECT_EVENTS` test | **BLOCKED (external ADB)** | Bypassed cleanly via `integration_test` / `WidgetTester` harness. Device read-only screenshots captured earlier remain valid ([device_01_launch.png](file:///C:/Users/Dhanush%20Kumar/.gemini/antigravity/brain/8720b358-f0bc-4594-9849-5e4bd23baab8/scratch/device_01_launch.png), [device_02_dashboard_portrait.png](file:///C:/Users/Dhanush%20Kumar/.gemini/antigravity/brain/8720b358-f0bc-4594-9849-5e4bd23baab8/scratch/device_02_dashboard_portrait.png)). |

---

## 2. Scenario-by-Scenario Live Evidence

### Scenario 1 — Product & GST (`LIVE-REG-20261228`) — **PASS**
- **Test Data:** Brand `InventQ Test`, Name `InventQ Test LIVE-REG-20261228-1798475049472 Coffee`, MRP `250.0`, Selling Price `200.0`, Buy Price `118.0` (inclusive), GST `18.0%`, Variant `Pack: 250g` (`visibleOnline: false` since backend enforces ≥1 image for online listing).
- **Endpoints:** `POST /sequences/barcode/generate` (×2), `POST /products`, `GET /products/99ff86dc-6d5e-46da-bf34-d7aab6e61bf9?shop_id=32f04045-...`
- **Actual Persisted Flutter Model Results:**
  - `generated_barcode`: `"2004925841210"`
  - `variant_barcode`: `"2006490817553"` → `reopened_variant_barcode`: `"2006490817553"`
  - `reopened_brand`: `"InventQ Test"`
  - `reopened_gst`: `18.0`
  - `reopened_mrp`: `250.0`
  - `reopened_variant_name`: `"250g"`
  - `reopened_variant_sku`: `"INV-INV-250-29J"`
- **Notes:** Parent `reopened_barcode` is `""` because `inventq-product-service` stores barcodes per-variant on `VARIANT` products. Also verified backend rule `422` when `is_online=True` without uploaded images or when shop digital store is offline.
- **UI Check:** `ProductCard` rendered with zero stock badges (`In Stock` / `Out of Stock` absent).

### Scenario 2 — Purchase, Charges, Landed Cost & Edit (`LIVE-REG-20261228`) — **PASS**
- **Test Data:** Supplier `Roasters LIVE-REG-20261228-1798475049472`, `gst_type: INCLUSIVE`, `split_type: VALUE`, Transport `₹50.00`, Other Charge `₹25.00`:
  - Row 0: Variant `250g`, qty `2`, buy `₹118.00`, GST `18%`, MRP `₹250.00`, Sell `₹200.00`
  - Row 1: Simple product, qty `5`, buy `₹100.00`, GST `18%`, MRP `₹140.00`, Sell `₹120.00`
- **Endpoints:** `POST /suppliers`, `POST /purchases`, `GET /purchases/810d5067-...`, `GET /purchases/shop/32f04045-...`, `PATCH /purchases/810d5067-...`
- **Expected vs Actual Financial Verification:**

| Metric | Independent Expected | Actual Flutter / API | Delta |
|---|---:|---:|---:|
| Subtotal (excl. GST) | `623.73` | `623.73` | `0.00` |
| Total GST (18%) | `112.27` | `112.27` | `0.00` |
| Grand Total (excl. extra charges) | `736.00` | `736.00` | `0.00` |
| Transport Charge | `50.00` | `50.00` | `0.00` |
| Other Charge (detail & list) | `25.00` | `25.00` | `0.00` |
| Row 0 Landed Cost / unit (excl. GST) | `112.03` | `112.03` | `0.00` |
| Row 1 Landed Cost / unit (excl. GST) | `94.94` | `94.94` | `0.00` |
| After Edit Buy Price | `118.00` | `118.00` | `0.00` |
| After Edit MRP | `250.00` | `250.00` | `0.00` |
| After Edit Sell Price | `200.00` | `200.00` | `0.00` |
| After Edit Grand Total | `736.00` | `736.00` | `0.00` |
| Supplier Name (not UUID) | `Roasters LIVE-REG-...` | `Roasters LIVE-REG-...` | Match |
| Variant Name | `250g` | `250g` | Match |

- **UI Check:** `PurchaseDetailScreen` displayed supplier name and **no `v1` label**.

### Scenario 3 — Sales & GST (`ORD-1`) — **FAIL**
- **Endpoints:** `POST /orders/carts` (`201`), `PUT /orders/carts/6c843810-.../items` (`200`), `POST /orders/carts/6c843810-.../checkout` (`201`), `GET /orders/16f738d7-...` (`200`).
- **Raw API Response Highlight:**
  - `is_gst_registered: true`, `grand_total: 200.0`, `payment_status: "PAID"`, `items[0].gst_percent: 18.0`, `items[0].unit_price: 200.0`, `items[0].line_total: 200.0` (header omits `total_taxable` / `total_gst`).
- **Expected vs Actual Flutter Result (`SaleRecordModel`):**

| Metric | Independent Expected | Actual Flutter | Status |
|---|---:|---:|---|
| `items[0].gstRate` | `18.0%` | `18.0%` | PASS |
| `items[0].taxableValue` | `169.49` | `169.4915...` | PASS |
| `items[0].gstAmount` | `30.51` | `30.5085...` | PASS |
| `calculationInfos.payable` | `200.00` | `200.00` | PASS |
| **`calculationInfos.totalTaxable`** | **`169.49`** | **`200.00`** | **FAIL** |
| **`calculationInfos.totalGst`** | **`30.51`** | **`0.00`** | **FAIL** |

- **Root Cause (Defect #1 — Flutter):** `OrderDtoMapper.fromBackendJson` reads missing header fields `calculation_infos.total_taxable` / `total_gst` instead of aggregating `items[].taxableValue` and `items[].gstAmount` when `is_gst_registered == true`.
- **Proposed Minimal Flutter-Only Fix:** In `lib/features/sales/data/mappers/order_dto_mapper.dart`, when backend omits header `total_taxable` / `total_gst` (or returns `0` while items carry non-zero GST on a GST-registered order), derive `totalTaxable` and `totalGst` by summing `items` (rounded to 2dp, matching React `SaleDetailPage`).

### Scenario 4 — Customer Payment Ledger (`ORD-2`) — **FAIL**
- **Endpoints:** `POST /customers` (`201`), `POST /orders/carts/.../checkout` (`CREDIT`, `₹200`), `POST /customers/.../clear-outstanding` (`CASH`, `₹100`), `GET /orders/payments/customer/1763b2f9-...` (`200`).
- **Raw API Response Highlight (`payments`):**
  - `OUTSTANDING_CLEAR`: `paid_amount: 100.0`, `remaining_amount: 100.0`, `payment_method: "CASH"` (`16:24:40.910Z`)
  - `ORDER_PAYMENT`: `paid_amount: 0.0`, `remaining_amount: 200.0`, `payment_method: "CREDIT"` (`16:24:40.023Z`)
  - `GET /orders/shop/...` for `ORD-2`: `paid_amount: 100.0`, `remaining_amount: 100.0`, `payment_method: "CREDIT"`, **`payment_splits: []`**.
- **Expected vs Actual:**

| Metric | Expected | Actual Flutter | Status |
|---|---:|---:|---|
| Customer outstanding after credit sale | `200.00` | `200.00` | PASS |
| Customer outstanding after ₹100 payment | `100.00` | `100.00` | PASS |
| Ledger entry count (no duplicates) | `2` | `2` | PASS |
| `invoiceNo` is not a UUID | `false` | `false` | PASS |
| **`ORDER_PAYMENT` running due** | **`200.00`** | **`100.00`** | **FAIL** |
| **`OUTSTANDING_CLEAR` running due** | **`100.00`** | **`0.00`** | **FAIL** |

- **Root Cause (Defect #2 — Flutter):** Because `ORD-2` returns `payment_splits: []` and `paid_amount: 100.0` (which already includes the post-sale `OUTSTANDING_CLEAR` payment), `CustomerOutstandingCalculator.computeLedgerRows` computes `initialDue = 200 - 100 = 100.0` and then subtracts the `₹100.00` `OUTSTANDING_CLEAR` payment a **second time** (`100 - 100 = 0.0`).
- **Proposed Minimal Flutter-Only Fix:** In `lib/features/customers/data/utils/customer_outstanding_calculator.dart`, prefer each ledger entry's backend-authoritative `outstandingAfter` (`remaining_amount`) when present, and initialize `orderInitMap` from the earliest `ORDER_PAYMENT` entry's `remaining_amount` / `payment_splits` rather than post-cleared `order.paidAmount`.

### Scenario 5 — Dashboard (Stock, GST Payable, ITC) — **FAIL**
- **Endpoints:** `POST /automations/jobs/analytics-sync` (unavailable in local stack — `inventq-automation-service` not launched by `run_all_services.ps1`), `GET /analytics/dashboard?include_gst=false` (`200`), `GET /purchases/shop/...` (`200`), `GET /orders/shop/...` (`200`), `GET /inventory/shop/...` (`200`).
- **Expected vs Actual (`DashboardData` / Raw `/analytics/dashboard`):**

| Metric | Independent Expected | Raw Backend API | Actual Flutter | Status |
|---|---:|---:|---:|---|
| Total Orders | `2` | `2` | `2` | PASS |
| Total Revenue (excl. GST) | `338.98` | `338.98` | `338.98` | PASS |
| Output GST (2 × 30.51) | `61.02` | `61.02` | `61.02` | PASS |
| Total Purchase Stocks | `7` | `7` | `7` | PASS |
| Current Stock Units (7 − 2) | `5` | `5` | `5` | PASS |
| Total Products | `2` | `2` | `2` | PASS |
| **Total Received Amount** | **`300.00`** | **`200.00`** | **`200.00`** | **FAIL (Backend)** |
| **Total Purchase Amount (excl. GST)** | **`623.73`** | **`736.00`** | **`736.00`** | **FAIL (Backend)** |
| **Total Landed Cost Sold (2 × 112.03)** | **`224.06`** | **`260.06`** | **`260.06`** | **FAIL (Backend)** |
| **Sold Items ITC (2 × 18.00)** | **`36.00`** | **`0.00`** | **`0.00`** | **FAIL (Backend)** |
| **Net GST Payable (61.02 − 36.00)** | **`25.02`** | **`61.02`** | **`61.02`** | **FAIL (Backend)** |

- **Root Cause (Defect #3 — Backend `inventq-analytics-service`):** Analytics ingested `PUR-1` without GST decomposition (`total_purchase_taxable: 736.0`, `total_procurement_itc: 0.0`, `sold_items_itc: 0.0`), used `effective_unit_cost` (`130.03` incl. GST) instead of `landed_cost_per_unit` (`112.03` excl. GST), and omitted the `₹100.00` `OUTSTANDING_CLEAR` payment from `total_received_amount`. Flutter faithfully rendered the backend response. *(Note: must be fixed in `inventq-analytics-service`, not masked in Flutter.)*

### Scenario 6 — Activity Logs — **PASS**
- **Endpoint:** `GET /activity-logs/shop/32f04045-...` (`200`) + parallel `_buildAuditIdLookup` calls (`200`).
- **Actual Result:** `13` events returned. Every sampled event had `actor_is_uuid: false`, `entity_is_uuid: false`, and human-readable `entity_name` / `record_ui_id` (`ORD-2`, `ORD-1`, `PUR-1`, `CUST-AB4683`, `Buyer LIVE-REG-...`, `INV-...`).

---

## 3. UI & Harness Notes
- **Previously observed minor UI polish (`ProductCard`):** Overflow menu `⋮` sits slightly low in the header row on [device_02_dashboard_portrait.png](file:///C:/Users/Dhanush%20Kumar/.gemini/antigravity/brain/8720b358-f0bc-4594-9849-5e4bd23baab8/scratch/device_02_dashboard_portrait.png).
- **Test harness note:** In [live_reg_20261228_test.dart](file:///d:/InventQ/mobile_app/test/live_reg_20261228_test.dart), `dio` keep-alive idle timer triggered `timersPending` at widget test teardown (all 6 API scenarios and widget assertions completed before teardown). Closing `HttpClient` idle connections with `dio.close(force: true)` before exiting `runAsync` resolves that harness-only warning.
- **No production app code, React code, or backend code was modified** during this regression run.

---

## 4. Prioritized Defects to Fix Next
1. **[Flutter — CRITICAL]** `OrderDtoMapper.fromBackendJson`: aggregate `items[].taxableValue` & `items[].gstAmount` into `BillTotals.totalTaxable` & `totalGst` when header omits them (fixes S3).
2. **[Flutter — CRITICAL]** `CustomerOutstandingCalculator.computeLedgerRows`: prevent double-subtraction of cleared credit payments when `payment_splits` is empty (fixes S4).
3. **[Backend — CRITICAL]** `inventq-analytics-service`: ingest GST split from purchases (`total_purchase_taxable`, `total_procurement_itc`, `sold_items_itc`), compute `total_landed_cost` excl. GST when `include_gst=false`, and include `OUTSTANDING_CLEAR` in `total_received_amount` (fixes S5).
4. **[Flutter — Minor UI]** Align `ProductCard` header `⋮` menu icon cleanly with category/SKU row.

**Final Status: `FAILED` — Not ready for production until Defects 1–3 are resolved and re-verified live.**


---

## 5. Post-Fix Verification & Before/After Results (2026-12-29)

### Flutter-Only Fixes Applied
1. **S3 (`lib/features/sales/data/mappers/order_dto_mapper.dart`):** When `is_gst_registered` is true and backend omits header `taxable_amount` / `gst_amount`, aggregates `items[].taxableValue` and `items[].gstAmount` (rounded to 2dp) and populates `taxGroups` with `CGST`/`SGST` breakdown (`cgst + sgst == gstAmount`). Non-GST orders remain exempt (`totalTaxable == payable`, `totalGst == 0.0`).
2. **S4 (`lib/features/customers/data/utils/customer_outstanding_calculator.dart`):** When `inventq-order-service` omits `payment_splits` on a credit order (returning post-cleared `paid_amount`), seeds `orderInitMap` from the initial `ORDER_PAYMENT` (`CREDIT`) entry's backend-authoritative `remaining_amount` (`outstandingAfter`) so subsequent `OUTSTANDING_CLEAR` payments are not subtracted twice.
3. **Minor UI (`lib/features/products/presentation/widgets/product_card.dart`):** Constrained `PopupMenuButton` inside a compact `24×24` zero-padded box so the `⋮` overflow icon aligns cleanly with the category/SKU header row.
4. **Harness guard (`test/live_reg_20261228_test.dart`):** Added `skip: !onDevice && !const bool.fromEnvironment('LIVE_REG_TEST')` (matching `m6`–`m8` convention), added strict S1–S4 financial and `ProductCard` alignment assertions, and preserved the original before-fix evidence file ([live_reg_20261228_evidence.json](file:///d:/InventQ/mobile_app/build/live_reg_20261228_evidence.json)) untouched.

### Before vs After Comparison

| Scenario / Check | Before Fix (Live Evidence) | After Fix (Automated Verified) | Live Re-Run Status |
|---|---|---|---|
| `flutter analyze --no-pub` | `No issues found!` | **`No issues found! (ran in 256.4s)`** | PASS |
| Full automated test suite | `473/473` passing (`4` skipped) | **`476/476` passing (`5` skipped, +3 new regression tests)** | PASS |
| S1 — Product & Variant GST | `18.0%`, MRP `250`, variant `250g`, barcode persisted | Unchanged (verified by suite) | Pending re-run *(Docker stopped)* |
| S2 — Purchase, Charges & Edit | Sub `623.73`, GST `112.27`, GT `736.00`, landed `112.03`/`94.94`, MRP/SP preserved | Unchanged (verified by suite) | Pending re-run *(Docker stopped)* |
| **S3 — Sales Header Taxable & GST** | `totalTaxable: 200.0`, `totalGst: 0.0` ❌ | **`totalTaxable: 169.49`, `totalGst: 30.51`, `CGST: 15.26`, `SGST: 15.25` ✅** *(non-GST stays `200.0` / `0.0`)* | **PASS (automated); live re-run blocked by Docker** |
| **S4 — Customer Ledger Running Due** | `ORDER_PAYMENT: 100.0`, `OUTSTANDING_CLEAR: 0.0` ❌ | **`ORDER_PAYMENT: 200.0`, `OUTSTANDING_CLEAR: 100.0` ✅** *(exact live payload replayed in unit test)* | **PASS (automated); live re-run blocked by Docker** |
| **S5 — Dashboard ITC / Landed Cost / Received** | Backend returned `itc: 0.0`, `taxable: 736.0`, `landed: 260.06`, `received: 200.0` ❌ | **Unchanged — NOT masked in Flutter.** Preserved as **outstanding backend defect** in `inventq-analytics-service`. | **FAIL (Outstanding Backend Defect)** |
| S6 — Activity Logs | `13` events, zero UUIDs ✅ | Unchanged | Previously PASS live |
| **`ProductCard` `⋮` Alignment** | Visually low relative to SKU row | **Vertical center delta `<= 6.0px` verified in widget test ✅** | PASS (automated) |

### Live Re-Run Blocker After Server Restart
- Following the overnight server restart, **Docker Desktop is stopped** (`npipe:////./pipe/dockerDesktopLinuxEngine` unavailable), so local infrastructure ports `5433` (PostgreSQL), `6380` (Redis), and `9200` (Elasticsearch) and gateway `8080` are down.
- Once Docker Desktop is started, re-run:
  1. `.\run_all_services.ps1 -SkipFrontend -KeepAlive`
  2. `cd mobile_app && flutter test --no-pub test/live_reg_20261228_test.dart --reporter expanded --dart-define=APP_ENV=local --dart-define=USE_MOCK_DATA=false --dart-define=LIVE_REG_TEST=true`

### Updated Overall Status
- **Flutter-side S3, S4, and `ProductCard` fixes:** **Verified cleanly by `flutter analyze` and `476/476` automated tests** *(live replay against `127.0.0.1:8080` awaiting Docker Desktop restart)*.
- **S5 Dashboard analytics:** **Remains `FAILED` due to outstanding backend defect in `inventq-analytics-service`** (original live failure evidence preserved untouched).
- **Overall Status:** **`FAILED` (not production-ready)** until `inventq-analytics-service` S5 defects are resolved and the live suite is re-executed green.

---

## 6. Post-Fix Live Regression Reverification (2026-12-29)

### Environment & Service Health
- **Docker Desktop & Infrastructure:** Started Docker Desktop and verified all local containers healthy: PostgreSQL (`127.0.0.1:5433`), Redis (`127.0.0.1:6380`), RabbitMQ (`127.0.0.1:5673`), Elasticsearch (`127.0.0.1:9200`), and MinIO (`127.0.0.1:9000-9001`).
- **Local Backend Stack:** Started via `.\run_all_services.ps1 -SkipFrontend -KeepAlive` (`16/16` microservices + Gateway `[UP] HTTP 200`, `disabled_services: []`):
  - Gateway `http://127.0.0.1:8080`, Authentication `8015`, Shop `8004`, Product `8005`, Utility `8006`, StockMovement `8011`, Inventory `8007`, Supplier `8001`, Customer `8002`, Employee `8003`, Purchase `8010`, Order `8012`, Analytics `8013`, Saga `8000`, Notification `8014`, DigitalStore `8017`.
- **Source Integrity:** Zero modifications made to Flutter, React, or backend source during this verification run. Original evidence file [live_reg_20261228_evidence.json](file:///d:/InventQ/mobile_app/build/live_reg_20261228_evidence.json) preserved untouched (`151940` bytes, `2026-12-28`).

### Live Test Execution Result
Command executed:
```text
flutter test --no-pub test/live_reg_20261228_test.dart --reporter expanded --dart-define=APP_ENV=local --dart-define=USE_MOCK_DATA=false --dart-define=LIVE_REG_TEST=true
```
- **Exit Code:** `1` (`00:38 +0 -1: Some tests failed.`)
- **Failure Location:** [live_reg_20261228_test.dart](file:///d:/InventQ/mobile_app/test/live_reg_20261228_test.dart#L627):
  ```text
  Expected: <623.73>
    Actual: <736.0>
  expect(data.afterEditPo.subtotal, 623.73);
  ```
- **Effect on Subsequent Checks:** Because the assertion threw at line `627` (inside the newly tightened S2 post-edit subtotal check, which was *not* asserted in the 2026-12-28 run), the test aborted **before** executing the live widget assertions for:
  - S3 (`order` header taxable/GST/`taxGroups` assertions, lines `634–639`),
  - S4 (`ledger` running balance assertions, lines `642–645`),
  - `ProductCard` `⋮` vertical alignment assertion (lines `648–665`),
  - `PurchaseDetailScreen` / `DashboardHeader` checks (lines `668–723`), and
  - Writing `build/live_reg_20261228_after_fix_evidence.json` *(confirmed absent on disk)*.
- **Honest Live Status:** S3, S4, and `ProductCard` remain **`PASS (automated only) / Live completion blocked by S2 failure`**, **not** live-verified PASS.

### Newly Uncovered Root Cause — `PATCH /purchases/{id}` Wipes Item GST (and Explains 4 of 5 S5 Failures)

Direct comparison of the preserved live evidence in [live_reg_20261228_evidence.json](file:///d:/InventQ/mobile_app/build/live_reg_20261228_evidence.json#L1347-L1395) (before `PATCH`) vs [lines 1613–1720](file:///d:/InventQ/mobile_app/build/live_reg_20261228_evidence.json#L1613-L1720) (during/after `PATCH`):

| Field | Before `PATCH` (`GET /purchases/810d5067-...`, `edit_count: 0`, `COMPLETED`) | After `PATCH` (`PATCH /purchases/810d5067-...`, `edit_count: 1`, `EDITED`) | Delta / Impact |
|---|---:|---:|---|
| `subtotal_amount` | `623.73` | **`736.0`** | `+112.27` (GST collapsed into subtotal) |
| `total_gst_amount` | `112.27` | **`0.0`** | **`-112.27` (all GST wiped)** |
| `grand_total` | `736.0` | `736.0` | Unchanged (masked the bug in the 2026-12-28 run) |
| `items[0].gst_percent` | `18.0` | **`0.0`** | Wiped to `0.0` |
| `items[0].landed_cost_per_unit` | `112.03` | **`130.03`** | `+18.00` (equals `effective_unit_cost` incl. GST) |
| `items[1].gst_percent` | `18.0` | **`0.0`** | Wiped to `0.0` |
| `items[1].landed_cost_per_unit` | `94.94` | **`110.19`** | `+15.25` (equals `effective_unit_cost` incl. GST) |

**Source Verification (Read-Only):**
1. **Flutter payload:** [purchase_dto_mapper.dart](file:///d:/InventQ/mobile_app/lib/features/purchases/data/mappers/purchase_dto_mapper.dart#L831-L859) (`toUpdatePayload`) calls `_itemPayload`, which **omits `gst_percent`** (matching the backend contract comment in React).
2. **Backend `POST` vs `PATCH` mismatch:** In [purchase_service.py](file:///d:/InventQ/inventq-purchase-service/app/services/purchase_service.py#L364-L378), `create_purchase` resolves `gst_percent` from `inventq-product-service` (`product_meta_map` / matching variant) before calling `compute_purchase_totals(enriched_items, ...)`. In `edit_purchase` ([purchase_service.py](file:///d:/InventQ/inventq-purchase-service/app/services/purchase_service.py#L916-L1009)), `new_items_raw` is passed **directly** into `compute_purchase_totals(new_items_raw, ...)` without resolving product/variant GST or preserving `old_it.gst_percent`, resetting `gst_percent` to `0.0`.
3. **React parity reference:** [phase7Mappers.ts](file:///d:/InventQ/market-place/src/services/api/phase7Mappers.ts#L1703-L1711) explicitly documents this backend defect (`planSafePurchaseEdit`: *"Backend `PurchaseItemInput` does not accept `gst_percent` and `PATCH /purchases/{id}` replaces item `gst_percent` with 0 when `items` is supplied."*).

### Revised Causal Attribution for S5 (`inventq-analytics-service`)

| S5 Metric | Expected | Raw Backend API | Revised Root Cause |
|---|---:|---:|---|
| `total_purchase_taxable` | `623.73` | `736.0` | **Downstream of `PATCH /purchases/{id}` GST wipe** (`subtotal_amount` became `736.0`) |
| `total_procurement_itc` | `112.27` | `0.0` | **Downstream of `PATCH /purchases/{id}` GST wipe** (`total_gst_amount` became `0.0`) |
| `sold_items_itc` | `36.00` | `0.0` | **Downstream of `PATCH /purchases/{id}` GST wipe** (`landed_cost_per_unit == effective_unit_cost`) |
| `total_landed_cost` | `224.06` | `260.06` | **Downstream of `PATCH /purchases/{id}` GST wipe** (`2 × 130.03 = 260.06`) |
| `net_gst_payable` | `25.02` | `61.02` | **Downstream of `sold_items_itc: 0.0`** |
| **`total_received_amount`** | **`300.00`** | **`200.00`** | **Independent backend defect in `inventq-analytics-service`:** [analytics_service.py](file:///d:/InventQ/inventq-analytics-service/app/services/analytics_service.py#L769-L789) sums `odata.get("paid_amount")` from order snapshots, omitting the `₹100.00` `OUTSTANDING_CLEAR` payment on `ORD-2`. |

### Updated Verification Matrix (2026-12-29)

| Check / Scenario | Before Fix (2026-12-28 Live) | Automated (2026-12-29) | Live Re-Run (2026-12-29) |
|---|---|---|---|
| `flutter analyze --no-pub` | `No issues found!` | `No issues found!` | — |
| Full automated test suite | `473/473` passing (`4` skipped) | `476/476` passing (`5` skipped) | — |
| S1 — Product & Variant GST | PASS | PASS | Executed inside `runAsync`; assertion at line `627` aborted before printing summary |
| **S2 — Purchase, Charges & Edit** | PASS *(post-edit `subtotal` was not asserted)* | Unchanged | **FAIL at line `627`: `afterEditPo.subtotal` expected `623.73`, actual `736.0`** (`PATCH /purchases/{id}` wiped GST) |
| S3 — Sales Header Taxable & GST | FAIL (`200.0` / `0.0`) | **PASS** (`169.49` / `30.51`, `CGST: 15.26`, `SGST: 15.25`) | **Pending live completion** (aborted at line `627`) |
| S4 — Customer Ledger Running Due | FAIL (`100.0` / `0.0`) | **PASS** (`200.0` / `100.0`) | **Pending live completion** (aborted at line `627`) |
| S5 — Dashboard Analytics | FAIL (backend) | Preserved as backend defect | **FAIL (backend defect)** — 4 ITC/cost/taxable mismatches driven by `PATCH /purchases/{id}` GST wipe + 1 independent `total_received_amount` mismatch |
| S6 — Activity Logs | PASS (`13` events, no UUIDs) | Unchanged | Previously PASS live (aborted before summary print) |
| `ProductCard` `⋮` alignment | Visually low | **PASS** (`<= 6.0px` delta) | **Pending live completion** (aborted at line `627`) |

### Recommended Next Fixes (Awaiting Approval — Not Applied)
1. **Backend (`inventq-purchase-service`):** Update `edit_purchase` in [purchase_service.py](file:///d:/InventQ/inventq-purchase-service/app/services/purchase_service.py#L916-L1009) to resolve `gst_percent` from `inventq-product-service` (matching `create_purchase`) or fall back to existing `old_it.gst_percent` so `PATCH /purchases/{id}` never wipes GST. *(Note: because `PurchaseItemInput` drops `gst_percent` on the backend, a Flutter-only fix cannot repair editing items with GST — it can only block/omit `items` on edit, matching React's `planSafePurchaseEdit`.)*
2. **Backend (`inventq-analytics-service`):** Fix `total_received_amount` in [analytics_service.py](file:///d:/InventQ/inventq-analytics-service/app/services/analytics_service.py#L769-L789) so post-checkout `OUTSTANDING_CLEAR` payments are included in the order snapshot / received total.
3. **Re-run** `flutter test --no-pub test/live_reg_20261228_test.dart --reporter expanded --dart-define=APP_ENV=local --dart-define=USE_MOCK_DATA=false --dart-define=LIVE_REG_TEST=true` once fixed to complete live verification of S1–S6 and produce `build/live_reg_20261228_after_fix_evidence.json`.

**Final Status: `FAILED` — Not ready for production.**
