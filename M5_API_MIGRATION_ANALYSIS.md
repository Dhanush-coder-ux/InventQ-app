# M5 API Migration Analysis — Customers & Employees

Date: 2026-12-17
Scope: `mobile_app` only. React `market-place` and backend services are read-only references.
Authority: backend source/OpenAPI > React reference > existing Flutter code.

## 1. Sources inspected

Backend
- `inventq-customer-service/app/api/v1/customers.py`, `app/schemas/entities.py`
- `inventq-employee-service/app/api/v1/employees.py`, `app/schemas/entities.py`
- `inventq-order-service` (customer orders, payments, clear-outstanding)
- `inventq-utility-service/app/api/v1/custom_fields.py` (customer custom fields)
- Gateway: all services under `/api/v1`.

React
- `src/services/api/customer.ts`, `employee.ts`, `rbac.ts`

Flutter
- `lib/features/customers/data/{repositories/api_customer_repository.dart, mappers/customer_dto_mapper.dart, models/*}`
- `lib/features/employees/data/{repositories/api_employee_repository.dart, mappers/employee_dto_mapper.dart, models/*}`
- `lib/features/suppliers/presentation/widgets/supplier_record_payment_sheet.dart` (payment path)

## 2. Customer Service contract (`/customers`)

| Method | Path | Notes |
|---|---|---|
| GET | `/customers/shop/{shop_id}` | `limit` 1..200, `offset`; `{shop_id,count,items}` |
| GET | `/customers/{customer_id}?shop_id=` | Detail |
| POST | `/customers` | Create; `X-Idempotency-Key` |
| PATCH | `/customers/{customer_id}?shop_id=` | Partial update |
| GET | `/customers/search?shop_id=&q=&city=&only_active=&limit=` | Elasticsearch |
| GET | `/customers/suggest?shop_id=&q=&size=` | Autocomplete |
| DELETE | *(none)* | Deletion unsupported → deactivate via PATCH `is_active:false` |

`CustomerCreateRequest`: `shop_id`, `full_name`, `email`, `phone`, `city` (required), `address`, `pincode`, `credit_enabled`, `credit_limit`, `payment_terms` (`7_DAYS|15_DAYS|30_DAYS|45_DAYS|90_DAYS`), `employee_id`, `is_active`.
Rules: `email` or `phone` mandatory; `credit_limit > 0` and `payment_terms` mandatory when `credit_enabled`.
`CustomerUpdateRequest`: all optional.
No outstanding/ledger endpoints on Customer Service. Outstanding and payment history belong to **Order Service**:
- `GET /orders/shop/{shop_id}` (filter by `customer_id`)
- `GET /orders/payments/customer/{customer_id}?shop_id=`
- `POST /orders/{order_id}/clear-outstanding?shop_id=` with `{amount, payment_method (CASH|UPI|BANK|CARD), note}`

## 3. Employee Service contract (`/employees`)

| Method | Path | Notes |
|---|---|---|
| GET | `/employees/shop/{shop_id}` | `limit` 1..200, `offset` |
| GET | `/employees/{employee_id}?shop_id=` | Detail |
| POST | `/employees` | Create; `X-Idempotency-Key` |
| PATCH | `/employees/{employee_id}?shop_id=` | Partial update |
| GET | `/employees/search?shop_id=&q=&city=&department=&role=&limit=` | Elasticsearch |
| GET | `/employees/suggest?shop_id=&q=&size=` | Autocomplete |
| DELETE | *(none)* | Deletion unsupported → 501 (deactivate instead) |

`EmployeeCreateRequest`: `shop_id`, `full_name`, `email`, `phone`, `salary`, `joined_date`, `address`, `department` (default `operations`), `role` (`SUPER_ADMIN|ADMIN|BILLER`), `city` (required), `is_active`.
`EmployeeUpdateRequest`: `full_name`, `email`, `phone`, `department`, `role`, `city`, `is_active`.

Employee authentication/invitations are not part of this service: the centralized `inventq-authentication-service` issues JWTs, and the Gateway enforces role authorization. React explicitly marks invitation verification/resend and employee deletion as unsupported. RBAC permissions are a client-side matrix (`rbac.ts`), while the server remains authoritative.

## 4. React → Flutter mapping

### Customers
| Flutter method | React | New backend call | Status |
|---|---|---|---|
| `getCustomers` | `customerApi.getCustomersByShopId` + client filters | `GET /customers/shop/{id}` (+ orders for stats) | Supported |
| `getCustomerById` | `getCustomerById` | `GET /customers/{id}?shop_id=` + custom values | Supported |
| `createCustomer` | `createCustomer` | `POST /customers` | Supported |
| `updateCustomer` | `updateCustomer` | `PATCH /customers/{id}?shop_id=` | Supported |
| `deleteCustomer` / `bulkDeleteCustomers` | explicit unsupported | none | **501** |
| `bulkImportCustomers` | client loop | repeated `POST /customers` | Supported |
| `getCustomerOrders` | `getCustomerOrders` | `GET /orders/shop/{id}` filtered by customer | Supported |
| `getClearingHistory` | `getCustomerPayments` | `GET /orders/payments/customer/{id}` | Supported |
| `recordPayment` | `clearOrderOutstanding` | `POST /orders/{order_id}/clear-outstanding` | Supported (order-scoped) |
| `recordCreditSale` | server-owned at checkout | no-op | Server-owned |
| custom field methods | `customerCustomFieldsApi` | `/custom-fields/definitions` & `/values` (`entity_type=customer`) | Supported (no edit/delete) |

### Employees
| Flutter method | React | New backend call | Status |
|---|---|---|---|
| `getEmployees` | `employeeApi.getEmployeesByShop` + client filters | `GET /employees/shop/{id}` | Supported |
| `getEmployeeById` | `getEmployeeById` | `GET /employees/{id}?shop_id=` | Supported |
| `createEmployee` | `createEmployee` | `POST /employees` | Supported |
| `updateEmployee` | `updateEmployee` | `PATCH /employees/{id}?shop_id=` | Supported |
| `deleteEmployee` / `bulkDeleteEmployees` | explicit unsupported | none | **501** |
| `resendVerificationInvite` / `verifyEmployeeInvite` | explicit unsupported | none | **501** |
| `getSeatQuota` | subscription page | no subscription endpoints | Local fallback (50 seats) |
| `fetchAllowedModules` | `rbac.ts` matrix | no backend endpoint | Local matrix (Gateway still enforces) |

## 5. Shop isolation and authorization

- Every customer/employee call carries the active shop id in the path or query; repositories reject empty/`string`.
- Order/payment calls also carry `shop_id`.
- Backend Gateway RBAC is authoritative: OWNER/SUPER_ADMIN full access; ADMIN and BILLER are restricted by role claims. The Flutter role matrix only shapes the UI.
- Employee records do not hold credentials; authentication is centralized.

## 6. Unsupported operations (explicit, no HTTP call)

- Customer delete / bulk delete (no routes).
- Customer direct balance edits (server-owned by Order checkout / clear-outstanding).
- Custom-field update/delete (utility service).
- Employee delete / bulk delete / invite resend / invite verification.
- Employee seat quota from subscriptions (no subscription service in the backend).

## 7. Planned Flutter changes

- `customer_dto_mapper.dart`: flat customer parsing and write payload, order payment ledger fields, utility custom-field normalization.
- `api_customer_repository.dart`: customer CRUD, order-derived stats/history, order-scoped payment, utility custom fields, 501s.
- `employee_dto_mapper.dart`: flat employee parsing and create/update payloads.
- `api_employee_repository.dart`: employee CRUD, local seat quota and RBAC matrix, 501s.
- `employee_providers.dart`: pass shop city for the required `city` field.
- `supplier_record_payment_sheet.dart`: single payment path (Order Service) to avoid double-clearing.
- Tests for both features plus cross-feature regression.

## 8. Verification plan

1. `flutter analyze`.
2. Customer and employee unit/repository tests.
3. M2/M3/M4 regression suites.
4. Full `flutter test` (the 3 dashboard/analytics failures remain tracked for M7).
5. Live Gateway smoke: customer CRUD + custom fields; employee CRUD; order/payment endpoints for the active shop.
