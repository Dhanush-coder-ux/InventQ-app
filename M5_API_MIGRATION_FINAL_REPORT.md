# M5 API Migration Final Report — Customers & Employees

Date: 2026-12-17
Scope: `mobile_app` only. React and backend services were not modified.
Analysis: `M5_API_MIGRATION_ANALYSIS.md`.

## 1. Completed customer operations

**PASS** for all backend-supported operations:
- Listing (`GET /customers/shop/{shop_id}`), details (`GET /customers/{id}?shop_id=`), creation (`POST /customers`, idempotency key), partial update (`PATCH /customers/{id}?shop_id=`).
- Search, filtering, pagination: shop list with `limit/offset`; client-side query, outstanding/cleared/credit filters, date range.
- Contact information and address: flat `email`, `phone`, `address`, `pincode`, `city`.
- Purchase/transaction history and statistics: order list filtered by customer, with outstanding/total-spent derived from real Order Service records.
- Outstanding balances: `GET /orders/payments/customer/{id}`, `POST /orders/{id}/clear-outstanding`.
- Custom fields via `inventq-utility-service` (`entity_type=customer`): list definitions, create definition, read/write values.

Unsupported and explicit (no HTTP call): customer delete and bulk delete (501; deactivate via `PATCH is_active:false`), direct customer balance edits (server-owned), custom-field edit/delete (501).

## 2. Completed employee operations

**PASS** for all backend-supported operations:
- Listing (`GET /employees/shop/{shop_id}`), details (`GET /employees/{id}?shop_id=`), creation (`POST /employees`), partial update (`PATCH /employees/{id}?shop_id=`).
- Search/filtering/pagination: shop list with `limit/offset`, client-side query/role/date filters.
- Roles, permissions, status, profile: `role` (`SUPER_ADMIN|ADMIN|BILLER`), `department`, `is_active`, profile fields, shop isolation.

Employee authentication is centralized in `inventq-authentication-service`; the Employee Service holds staff records only. RBAC remains a local UI matrix while the Gateway enforces the JWT role server-side.

Unsupported and explicit (no HTTP call): employee delete and bulk delete (501; deactivate instead), invitation resend/verification (501), subscription seat limits (no subscription endpoints → local fallback quota).

## 3. Endpoint mappings

| Flutter method | Endpoint |
|---|---|
| `getCustomers` | `GET /customers/shop/{shop_id}` + `GET /orders/shop/{shop_id}` (stats) |
| `getCustomerById` | `GET /customers/{id}?shop_id=` + `GET /custom-fields/values/customer/{id}` |
| `createCustomer` | `POST /customers` |
| `updateCustomer` | `PATCH /customers/{id}?shop_id=` |
| `getCustomerOrders` | `GET /orders/shop/{shop_id}` filtered by `customer_id` |
| `getClearingHistory` | `GET /orders/payments/customer/{id}?shop_id=` |
| `recordPayment` | `POST /orders/{order_id}/clear-outstanding?shop_id=` |
| `getEmployees` | `GET /employees/shop/{shop_id}` |
| `getEmployeeById` | `GET /employees/{id}?shop_id=` |
| `createEmployee` | `POST /employees` |
| `updateEmployee` | `PATCH /employees/{id}?shop_id=` |

## 4. Old API references removed

Verified by grep in the customer/employee feature code:
- `/customers/by/shop/*`, `/customers/by/id/*`, `/customers/outstanding/clear`, `/customers/outstanding/add`, `/customers/cleared-histories/*`, `/customers/{shop}/bulk-delete`, `/customers/bulk`, `/customers/custom-fields*`.
- `/orders/by/customer/*`, `/orders/status`.
- `/employees/by/shop/*`, `/employees/by/{shop}/*`, `DELETE /employees/*`, `/employees/{shop}/bulk-delete`, `/employees/verify/*`, `/employees/modules/allowed`, `/shops/subscriptions/*` (seat quota).

The supplier/customer payment sheet now calls the Order Service once (no duplicate outstanding clearing).

## 5. Files created and modified

Created
- `M5_API_MIGRATION_ANALYSIS.md`
- `M5_API_MIGRATION_FINAL_REPORT.md`

Modified (source)
- `lib/features/customers/data/mappers/customer_dto_mapper.dart`
- `lib/features/customers/data/repositories/api_customer_repository.dart`
- `lib/features/employees/data/mappers/employee_dto_mapper.dart`
- `lib/features/employees/data/repositories/api_employee_repository.dart`
- `lib/features/employees/data/providers/employee_providers.dart`
- `lib/features/suppliers/presentation/widgets/supplier_record_payment_sheet.dart`
- `lib/features/sales/data/repositories/api_sales_repository.dart` and `lib/features/sales/data/mappers/order_dto_mapper.dart` (deterministic sort/date fallback to remove an order-dependent flake; no behavior redesign)

Modified (tests)
- `test/features/customers/api_customer_repository_test.dart`
- `test/features/employees/api_employee_repository_test.dart`
- `test/phase3_parity_regression_test.dart`
- `test/phase6_secondary_pages_exports_bulk_ops_test.dart`
- `test/features/settings/api_settings_repository_test.dart` (employee fixture path)

## 6. Unit test results

| Check | Result |
|---|---|
| `flutter analyze` | **No issues found** |
| `test/features/customers` + `test/features/employees` | **37 passed** |
| Phase 6 + sales feature tests | **28 passed** |
| Full suite | **407 passed / 3 failed** |

## 7. Regression results

- M2 (settings + digital store): **72 passed**
- M3 (products + inventory): **21 passed**
- M4 (suppliers + purchases + returns + payment history): **48 passed** in the M4 subset
- Full suite: only the 3 pre-existing dashboard/analytics failures remain, tracked for M7 and untouched.

## 8. Live Gateway smoke results

Against `http://127.0.0.1:8080/api/v1` with a fresh dev user/shop: **16/16 checks passed**.

- Customer: `POST /customers` (generated `ui_id`), `GET /customers/shop/{id}`, `GET /customers/{id}`, `PATCH /customers/{id}`.
- Customer custom fields: `POST /custom-fields/definitions` (`entity_type=customer`), `POST /custom-fields/values`, `GET /custom-fields/values/customer/{id}`.
- Employee: `POST /employees`, `GET /employees/shop/{id}`, `GET /employees/{id}`, `PATCH /employees/{id}`.
- Order integration: `GET /orders/shop/{id}`, `GET /orders/payments/customer/{id}`, cart create + item + checkout, and `POST /orders/{id}/clear-outstanding` followed by a non-empty payment history.

## 9. Unsupported backend operations

- Customer delete / bulk delete (no route) → 501.
- Customer direct balance edits (no route) → 501; use order-scoped clear-outstanding.
- Custom-field update/delete → 501.
- Employee delete / bulk delete / invite resend / invite verification → 501.
- Subscription-based employee seat limits → local fallback (no subscription service in the backend).

## 10. Remaining blockers

1. Dashboard/analytics (3 failing tests) is M7 scope.
2. Employee seat quotas and plan limits cannot be authoritative until a subscription service exists.
3. Customer/employee deletion is unavailable by backend design; deactivation is the supported path.

## 11. Final status

**M5: PASS** with supporting evidence: analyzer clean, customer/employee tests green, M2/M3/M4 regression green, full suite limited to the 3 tracked M7 dashboard failures, and 16/16 live Gateway checks including customer payment history.
