# M6 API Migration Final Report — Orders, Checkout, Payments & Returns

Date: 2026-12-17  
Scope: Flutter `mobile_app` only. React and backend source were read-only references.
Analysis: `M6_API_MIGRATION_ANALYSIS.md`.

## 1. Executive summary

Flutter Orders, POS cart/checkout, outstanding payment mapping, and sales returns/exchanges now call the routes implemented by `inventq-order-service`. The client uses the shared authenticated `ApiClient`, active shop context, server calculations, and checkout idempotency. Return requests are submitted as a single atomic batch, leaving inventory and payment side effects to the backend.

**M6 passed the live Gateway sale, payment, return, customer history, and online delivery checks and ran on the Windows Flutter desktop target.** The device run also verified an exchange and submitted an online return request from the Flutter form. Invoice printing reached the Windows print driver. See the device evidence below for the output result.

## 2. Completed functionality

### Orders
- Shop order listing uses `GET /orders/shop/{shop_id}` with 0-based `offset`, supported `channel`, and a maximum page size of 200; unsupported query filters run locally.
- Order detail uses `GET /orders/{order_id}?shop_id=`.
- Online lifecycle uses `PATCH /orders/{order_id}/status?shop_id=` with supported states and OTP verification on `DELIVERED`.
- Online return/exchange request uses `POST /orders/{id}/return-exchange-request?shop_id=`.
- Return/exchange records use the supported shop/order history routes. Unsupported standalone request approval/rejection and serial assignment are explicit errors.

### Checkout and billing
- Flutter creates Redis carts, upserts/removes lines, and checks out through `/orders/carts` routes.
- Cart line payloads use backend product/variant IDs, serial names, discounts, and expected-value checks. Fractional quantities fail explicitly because the service schema requires integers.
- Checkout sends customer association, bill discount/round-off checks, and supported split payments. Backend totals and inventory changes remain authoritative.
- A stable idempotency key is reused for retries on the same cart. Cart edits reset the key. Credit-only checkout sends `payment_splits: []`, as required for customer credit.
- Unsupported cart cancellation is local only; carts expire through the service TTL.

### Payments
- Checkout supports Cash, UPI, Bank, Card, and customer credit.
- Existing M5 customer payment history and outstanding clearance remain the single payment-history integration. No duplicate client-side balance updates were added.

### Returns and exchanges
- Returns use one `POST /orders/{id}/return` request for all selected items, with `return_qty`, `serial_numbers`, and optional settlement splits.
- Exchanges use `POST /orders/{id}/exchange` with the schema's `return_items` and `exchange_items` fields.
- Flutter does not call inventory movements or customer balance writes after these operations. Service behavior restores/deducts stock and adjusts order/payment records.
- Return history uses `/orders/returns-exchanges/*`; standalone refund/payment and request-approval routes are not invented.

## 3. Endpoint mapping and removed integrations

| Flutter operation | Backend route |
|---|---|
| Cart create / line upsert / remove / checkout | `POST /orders/carts`; `PUT /orders/carts/{cart_id}/items`; `POST /orders/carts/{cart_id}/checkout` |
| Order list / detail / status | `GET /orders/shop/{shop_id}`; `GET /orders/{order_id}`; `PATCH /orders/{order_id}/status` |
| Return request / return / exchange | `POST /orders/{order_id}/return-exchange-request`; `POST /orders/{order_id}/return`; `POST /orders/{order_id}/exchange` |
| Return history / details | `GET /orders/returns-exchanges/shop/{shop_id}`; `GET /orders/{order_id}/returns-exchanges`; `GET /orders/returns-exchanges/{record_id}` |
| Customer payment history / outstanding | `GET /orders/payments/customer/{customer_id}`; `POST /orders/{order_id}/clear-outstanding` (existing M5 path) |

Removed M6 calls to legacy `/cart/*`, direct `POST /orders`, `/orders/status`, `/orders/verify-delivery`, `/orders/{shop}/{id}`, `/returns/*`, and `/exchanges`. Obsolete `/cart`, `/returns`, and `/exchanges` constants and legacy cart/order request builders were removed.

## 4. Unsupported backend functionality

- Orders are created through cart checkout; no standalone create, arbitrary update, delete, or generic cancellation route exists. Online cancellation is only the supported status transition.
- No standalone payment-create or payment-method CRUD exists. Checkout splits and order-scoped outstanding clearance are the supported writes.
- No standalone return approval/rejection or refund endpoint exists; process online requests through return/exchange routes.
- Checkout schema has no `include_gst` or billing type field; those UI choices cannot be persisted as independent backend order attributes.
- Order Service quantity schemas require whole numbers.
- Flutter invoice/PDF rendering remains local presentation; no invoice-generation API was found.

## 5. Files changed

- `lib/core/constants/api_endpoints.dart`
- `lib/features/billing/data/models/payment_split_model.dart`
- `lib/features/billing/data/providers/pos_controller.dart`
- `lib/features/billing/data/repositories/api_billing_repository.dart`
- `lib/features/billing/presentation/widgets/pos_payment_tab.dart`
- `lib/features/orders/data/repositories/api_order_repository.dart`
- `lib/features/sales/data/mappers/order_dto_mapper.dart`
- `lib/features/sales/data/repositories/api_sales_repository.dart`
- `lib/features/sales/presentation/screens/return_order_screen.dart`
- `test/features/billing/api_billing_repository_test.dart`
- `test/features/orders/api_order_repository_test.dart`
- `test/features/sales/api_sales_repository_test.dart`
- `test/phase6_secondary_pages_exports_bulk_ops_test.dart`
- `test/m6_live_gateway_test.dart` (opt-in test using a disposable account, shop, product, and customer)
- `integration_test/m6_windows_workflow_test.dart` (Windows desktop run, with live fixtures and the native print dialog)
- `pubspec.yaml` and `pubspec.lock` (Flutter SDK integration test dependency)
- `M6_API_MIGRATION_ANALYSIS.md`
- `M6_API_MIGRATION_FINAL_REPORT.md`

No React source or backend service was modified.

## 6. Verification

| Verification | Result |
|---|---|
| `flutter analyze` | **No issues found** |
| Billing/Orders/Sales repository and Phase 6 tests | **27 passed** |
| Full Flutter test suite | **408 passed, 3 failed, 1 skipped**. The same three dashboard/analytics tests failed at baseline. The live suite is opt-in. |
| Live Gateway | **Passed** with disposable data and JWT authentication. A shop-scoped read with an unrelated shop ID returned 404. The earlier unauthenticated probe returned 401. |
| Flutter workflow with live data | **Passed** through the POS controller and production Billing, Customer, Sales, and Order repositories. The Sale Details widget rendered the refund from the live sale response. |
| Windows desktop device | The exchange persisted and displayed in Sale Details, and the online return form submitted to the live Gateway. The combined integration test failed at its final assertion because the PDF save dialog timed out. |
| M2–M5 regression | Included in full suite; no additional failures outside the 3 known dashboard/analytics tests |

### Live evidence

The successful run used `http://127.0.0.1:8080/api/v1`, disposable shop `9f021ac7-8455-4688-8fae-2f2a1b6f4f4c`, and offline order `a8d224ed-de6b-4951-8de1-05fa7dec916c` (ORD-1).

| Workflow | Observed result |
|---|---|
| Sale and retry | POS sold two units for 200 with 100 Cash and 100 customer credit. After the test dropped the first successful response, Flutter retried with the same key and got the original order. Stock went from 10 to 8 and stayed at 8 on both the Flutter retry and a direct Gateway replay. |
| Customer and payment | The order appeared in the customer's history. A Bank payment of 100 cleared the remaining balance. The payment ledger grew from one entry to two. |
| Partial return | Sales returned one unit and recorded a cash refund of 100. Stock rose from 8 to 9. The stock movement ledger contained exactly two changes for the order, −2 and +1. The payment ledger grew to three entries. |
| Return detail | Both the order history and the return record endpoint returned the persisted refund. The Flutter Sale Details Returns tab showed its record ID and Refund label. |
| Online lifecycle | ORD-2 appeared in Flutter's online order list and progressed through Accepted, Out for Delivery, and Delivered using the issued OTP. |

Live verification exposed two client defects. Checkout now replays an uncertain submission directly because a successful checkout consumes the Redis cart. Sales detail now reads the persisted return history and uses the Order Service's totals, channel, line totals, and payment split fields.

To reproduce from `mobile_app`, with the local Gateway and its upstreams running:

```powershell
flutter test --no-pub --dart-define=M6_LIVE_TEST=true test/m6_live_gateway_test.dart
```

The test registers a fresh local account and creates isolated fixtures on each run. The disposable records were retained as test evidence.

## 7. Baseline and remaining issues

The pre-change full-suite baseline was **407 passed / 3 failed**. The failures were the two `api_dashboard_repository_test.dart` cases and one `phase4_dashboard_analytics_test.dart` case recorded in the analysis; all are M7 dashboard/analytics scope. An earlier M4 report lists 411 passed / 3 failed; the four-pass difference is not explained by available evidence.

### Windows device evidence

The Windows integration test used disposable shop `c5b20857-fbca-4ec9-8bf8-88c7f6b4b015` and invoice source order `c2cb1b11-efd3-4e4c-8eae-27d8b322ffcd` (ORD-1).

| Workflow | Observed result |
|---|---|
| Exchange | The Flutter Return Wizard controller recorded `EXC-003BBE` through the live Sales repository. The persisted exchange had one returned item, one replacement, zero settlement, and unchanged stock at 8. Its record appeared alongside the refund in the Returns tab. |
| Online return request | The test selected an item in the Flutter return request form for delivered ORD-2, entered a reason, and submitted. Flutter displayed the success message and the live request list contained ORD-2. |
| Invoice printing | The Windows Flutter invoice preview displayed ORD-1 and opened native Print Setup. Microsoft Print to PDF was selected in A4 portrait and the driver opened its Save Print Output As dialog. The automation tool could read the dialog but could not target its editable field. The run timed out waiting for the PDF, so completed print output remains unverified. |

Run the Windows test from `mobile_app`:

```powershell
flutter test -d windows --no-pub integration_test/m6_windows_workflow_test.dart
```

The test prints a unique output path. Use Microsoft Print to PDF and save to that path when the driver prompts. The test verifies that the output exists and begins with the PDF signature. It uses real Windows widgets and printing, with disposable data supplied through the live Gateway. The test enters the feature screens directly and does not exercise app sign-in or navigation from the home screen. No Android, iOS, or physical printer was used.

The three existing dashboard failures remain tracked for M7.

