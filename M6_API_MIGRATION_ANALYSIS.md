# M6 API Migration Analysis — Orders, Checkout, Payments & Returns

Date: 2026-12-17
Scope: `mobile_app` only. React (`market-place`) and backend are read-only authorities.
Contract precedence: backend route/schema/service implementation > React integration reference > existing Flutter behavior.

## 1. Workspace and baseline

The workspace has `market-place/`, `mobile_app/`, `inventq-order-service/`, and `inventq-gateway/`. M3, M4, and M5 analysis/final reports exist in `mobile_app/`; no M2 report was present in the requested set. The earlier order integration report is `docs/phase-7.6-order-integration-report.md` and describes React's integration with the same Order Service.

Baseline command: `flutter test` in `mobile_app/` (2026-12-17). Result: 407 passed, 3 failed. This matches the M5 report's count. The M4 report records 411 passed / 3 failed (four additional passes); available reports do not explain the difference, so no cause is inferred. Failure names are being captured separately; the known dashboard/analytics ownership is M7 per the M5 report. The baseline also printed a Google Fonts network load warning.

## 2. Sources inspected

- React: `market-place/src/services/api/order.ts`, `phase7Mappers.ts`, `schemas.ts`, `src/features/billing/pages/Billing.tsx`, Order and Sales/Return workflows, and `docs/phase-7.6-order-integration-report.md`.
- Backend: `inventq-order-service/app/api/v1/orders.py`, `app/schemas/order.py`, `app/services/order_service.py`, downstream clients and route behavior; Gateway routes are service-prefixed under `/api/v1/orders`.
- Flutter: `features/orders` repository/models/mapper/providers/screens; `features/billing` repository/models/payment splits; `features/sales` repository/mapper/return models; active `ApiClient` and endpoint constants.

## 3. Backend contract and React mapping

| Workflow | Backend route | Flutter contract/action |
|---|---|---|
| Cart create | `POST /orders/carts` | body `{shop_id, channel: OFFLINE|ONLINE, customer_id?}`; returns cart |
| Cart read | `GET /orders/carts/{cart_id}?shop_id=` | server cart state and totals |
| Cart line upsert/remove | `PUT /orders/carts/{cart_id}/items?shop_id=` | `{product_id, variant_id?, qty, batch_name?, serial_numbers?, discount_enabled, line_discount_mode?, line_discount_value?}`; `qty=0` removes |
| Checkout | `POST /orders/carts/{cart_id}/checkout?shop_id=` | customer, bill discount/round-off checks and `payment_splits`; checkout accepts `X-Idempotency-Key` |
| Shop orders | `GET /orders/shop/{shop_id}?channel=&limit=&offset=` | 0-based offset, max limit 200; envelope `{shop_id,count,items}` |
| Order detail | `GET /orders/{order_id}?shop_id=` | full order, items and payment history |
| Online status | `PATCH /orders/{order_id}/status?shop_id=` | `{status, delivery_otp?, note?}`; enum ACCEPTED, OUT_FOR_DELIVERY, DELIVERED, CANCELLED |
| Outstanding summary | `GET /orders/outstanding/summary?shop_id=` | server-owned aggregate |
| Customer payment history | `GET /orders/payments/customer/{customer_id}?shop_id=` | server ledger |
| Clear outstanding | `POST /orders/{order_id}/clear-outstanding?shop_id=` | `{amount, payment_method: CASH|UPI|BANK|CARD, note?}`; one backend payment mutation |
| Online return/exchange request | `POST /orders/{id}/return-exchange-request?shop_id=` | `{request_type, reason, items:[{order_item_id,return_qty,serial_numbers?}]}` |
| Process return | `POST /orders/{id}/return?shop_id=` | atomic batch `{items:[...], payment_splits?, note?}` |
| Process exchange | `POST /orders/{id}/exchange?shop_id=` | `{return_items, exchange_items, payment_splits?, note?}` |
| Return/exchange history | `GET /orders/returns-exchanges/shop/{shop_id}?record_type=&order_id=&limit=&offset=` | `{shop_id,count,items}` |
| Order return/exchange history | `GET /orders/{id}/returns-exchanges?shop_id=&record_type=` | associated records |
| Return/exchange detail | `GET /orders/returns-exchanges/{record_id}?shop_id=` | single record |

React uses Redis cart operations, server-authoritative totals, idempotency key per checkout attempt, and the status/return routes above. Its mapper excludes credit from immediate checkout payment splits and retains `ON_CREDIT` for settlement. React correctly processes multiple returned lines atomically in one call.

## 4. Existing Flutter mapping and gaps

- `ApiOrderRepository` currently calls legacy list/detail/status/verification and return-request routes (`/orders/{shop}/{id}`, `/orders/status`, `/orders/verify-delivery`, `/orders/return-requests/*`, `/returns/requests/*`). It requests backend-unsupported filters and 1-based offsets, uses fallback response objects, and attempts return-request approval routes absent from this service.
- `ApiBillingRepository` currently calls `/cart/init`, `/cart/add`, `/cart/remove`, `/cart/cancel`, and posts an order directly to `/orders`. Its `_reserveCartItems` issues concurrent requests for every item, and retry recovery resubmits checkout without a stable idempotency key.
- `ApiSalesRepository` reads legacy `/{shop}/{order}` paths. Refund mode sends one request per returned item to `/returns`, which contradicts backend's atomic batch route and risks partial commits. Exchange uses `/exchanges` with a legacy payload. It does not use current return history routes.
- `ApiEndpoints` already defines the new route builders, alongside stale `/cart`, `/returns`, and `/exchanges` constants. `OrderDtoMapper` supports much of the new backend DTO but its cart/create payload methods are legacy shaped.

## 5. Request/response and business behavior

Checkout cart requests target products/variants and quantity, not frontend inventory IDs. Checkout payment splits use `{payment_method, amount}` with CASH/UPI/BANK/CARD/ON_CREDIT. A registered customer may carry unpaid credit; walk-in payment must cover the total. Backend totals and stock validation are authoritative. `X-Idempotency-Key` is the backend retry guard.

The Order Service checkout deducts stock and records order/payment history as part of the server transaction/workflow. Flutter must not call inventory deduction or customer balance mutations after checkout. Clear outstanding is a separate order-scoped transaction and should be invoked exactly once; history and outstanding must be read back from Order Service.

Returns are one atomic request with item quantities and optional settlement splits. Backend service restores inventory and records the return/exchange ledger; settlement updates/refunds payment or on-credit amounts according to service logic. The client must not make separate stock movements, refunds, or customer balance edits. Online returns require the order's return-request state. Return/exchange listing and detail use the records endpoints, not a separate return-request service.

## 6. Authentication and isolation

Use the existing authenticated `ApiClient` (JWT interceptor/refresh). Every cart includes active `shop_id`; cart/order/return/status operations pass shop ID by required query parameter or path. Never derive or hardcode another shop. Gateway authorization remains authoritative.

## 7. Unsupported functionality / contract differences

- No standalone order create/update/delete/cancel route exists. Orders are created only through cart checkout. Order edits and deletion are unsupported. For online cancellation, use the supported status transition only where service rules permit it.
- No arbitrary POS bill-level tax/GST override or custom total write: backend calculates prices/tax; optional expected subtotal/discount/final values are validation checks. Bill discounts and round-off exist in checkout schema subject to service rules.
- No standalone payment-create or payment-method CRUD route; checkout splits and clear-outstanding are the supported payment writes. No payment deletion/refund endpoint independent of return processing.
- No standalone return request approval/rejection/status route. Online requests transition to RETURN_REQUESTED/EXCHANGE_REQUESTED and are processed through atomic return/exchange operations.
- No server-side free-text order search/date/payment filters in `list_shop_orders`; search/filter can be local over fetched pages. Pagination is 0-based.
- Invoice rendering is a Flutter presentation/PDF workflow; no invoice-generation API route was found.

## 8. Implementation plan

1. Replace `ApiOrderRepository` list/detail/status/OTP/return-request routes with actual service endpoints, correct offset semantics, and explicit unsupported responses for unavailable operations.
2. Move billing cart initialization, line synchronization/removal, and checkout to Redis cart endpoints; pass customer/payment split/check totals; keep a stable idempotency key during one attempt; map actual response and surface server failures without synthetic successful records.
3. Move sales order reads and return/exchange to `/orders/shop`, `/orders/{id}`, and atomic order-scoped routes; map item IDs and settlement splits to schema names; add return history/detail through existing interfaces where supported.
4. Add/adjust repository tests for endpoints, payloads, idempotency, one-call batch return, and unsupported routes. Keep existing UI/state management.
5. Run analyzer, targeted and regression tests, full suite; verify Gateway only if services are running and disposable credentials/data are available. Report verification levels separately.

### Baseline failure identity

The 3 current baseline failures are:
- `test/features/dashboard/api_dashboard_repository_test.dart`: `getDashboardData aggregates /analytics-dashboard/ with enrichment lists`.
- `test/features/dashboard/api_dashboard_repository_test.dart`: `getDashboardData tolerates enrichment failures and syncDashboard posts params`.
- `test/phase4_dashboard_analytics_test.dart`: `All Time omits date range and Custom + Supplier passes explicit query params`.

The first post-change full-suite run also found two stale M6 contract assertions in `test/phase6_secondary_pages_exports_bulk_ops_test.dart` (the removed `online_delivered_only` filter and public unauthenticated delivery verification). Those assertions were updated to test local status filtering, 0-based supported pagination, and the authenticated `PATCH /orders/{id}/status` route.

### Gateway access

Read-only probe: `GET http://127.0.0.1:8080/api/v1/orders/shop/m6-contract-probe?limit=1&offset=0` returned HTTP 401 with `Authentication required. Missing Bearer token.` This confirms Gateway route/auth behavior only. A proposed live workflow setup would create persistent user/shop/product/customer/order records; automatic command review rejected that mutation script. Therefore no live order, inventory, payment, return, or Flutter UI workflow is claimed as verified.
