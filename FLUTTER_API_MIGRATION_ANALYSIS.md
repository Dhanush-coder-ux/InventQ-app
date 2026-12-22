# InventQ Flutter App — API Migration Analysis

**Date:** 2026-12-17  
**Scope:** `D:\InventQ\mobile_app` (Flutter) only.  
**Reference app:** `D:\InventQ\market-place` (React, read-only).  
**Final contract authority:** new `inventq-*` FastAPI microservices behind `inventq-gateway` (`D:\InventQ\inventq-gateway\app\main.py`, service routers, and `D:\InventQ\docs\new-backend-openapi.yaml`).

---

## 1. Executive Summary

The Flutter app currently targets the legacy "Hyperlocal" API family:

* Gateway base URL ends in `/api` and defaults to port `8000`, while the new gateway serves every service under `/api/v1` on port `8080`.
* `lib/core/constants/api_endpoints.dart` contains legacy paths (`/auth/login`, `/auth/login-url`, `/auth/poll-status`, `/auth/revoke`, `/shops/by/user/...`, `/inventories/*`, `/stockmovadj/*`, `/cart`, `/returns`, `/exchanges`, `/analytics-dashboard`, `/utilities/*`, `/printer/*`, `/shops/subscriptions`) that **do not exist** in the new backend.
* Live repositories build legacy request bodies (`contact_infos`, `location_infos`, `business_infos`, `shop_id` in body paths, etc.) and parse legacy nested responses, while the new backend accepts flat snake_case request schemas and returns flat DTOs.
* The live login screen only supports the removed legacy browser-DAuth flow (and throws `UnsupportedError` for OTP in live mode). The new auth service contract is email/password, email OTP, forgot/reset password, platform config, `/auth/me`, and `POST /auth/refresh` with `{refresh_token}` only.
* Several legacy client features have **no backend equivalent** in the new backend (subscriptions, shop/product/customer/supplier/employee deletion, //business opening-hours standalone routes, delivery zones, printer network endpoints, server-side exports, standalone PO/GRN/Production, analytics sync safety gate, etc.). These must surface explicit `501 Not Supported` errors instead of calling non-existent routes; local-only features (receipt/invoice templates, printer device registry, keyboard shortcuts) stay local.

The migration will keep the existing Flutter UI, Riverpod architecture, navigation and models, but replace the network contract layer and all `Api*Repository` / DTO-mapper behaviour feature by feature, update API unit tests to the new backend contract, and verify against the live dev backend plus `flutter run`/release APK builds.

---

## 2. Scope, Constraints & Method

* **Only `mobile_app` is modified.** No React or backend source changes.
* **Preserve UI/navigation/workflows** (screens, routes, Riverpod providers, models).
* **No duplicate API client** — keep the single `ApiClient`/`Dio` stack and its interceptors.
* **No mock fallback hiding live failures** — when `USE_MOCK_DATA=false`, only live repositories are used; failures surface as typed `ApiException`s.
* **No invented endpoints** — every live endpoint must exist in `inventq-gateway` route table + target service router/OpenAPI.
* **Secure storage** — tokens remain in `flutter_secure_storage` (`SecureTokenStorage`); no plain-text token persistence.
* **Environment flags** — `--dart-define=APP_ENV=dev|prod --dart-define=USE_MOCK_DATA=false`; optional `--dart-define=API_BASE_URL=...` override remains.

Method: static audit of Flutter API call sites against gateway route table (`inventq-gateway/app/main.py`), service routers (`.logs/backend_routes.txt` derived from backend sources), OpenAPI schemas (`docs/new-backend-openapi.yaml`), and the already-migrated React API modules (`market-place/src/services/api/*.ts`).

---

## 3. Core Configuration, Transport & Auth Findings

### 3.1 Base URL & Endpoint Normalization

| Item | Current Flutter | New backend / React reference |
| :--- | :--- | :--- |
| Local base URL | `http://127.0.0.1:8000/api` / `http://10.0.2.2:8000/api` | `http://127.0.0.1:8080/api/v1` (React `VITE_GATEWAY_URL`, Android emulator `http://10.0.2.2:8080/api/v1`) |
| Dev/staging | `https://dev.gateway.inventq.in/api` | `https://dev.gateway.inventq.in/api/v1` |
| Production | `https://gateway.inventq.in/api` | `https://gateway.inventq.in/api/v1` |
| Path normalization | strips `/api/` only | base URL already ends `/api/v1`; strip accidental `/api/v1` or `/api` prefixes on endpoints |
| WebSocket | `gatewayBaseUrl + path` | gateway proxy: `ws(s)://<gateway>/ws/notifications/{shop_id}` (backend notification WS is `/notifications/ws/{shop_id}` behind gateway `/ws/notifications/{shop_id}`) |

**Decision:** `gatewayBaseUrl` resolves to the `/api/v1` root. `normalizeEndpoint` strips leading `/api/v1` (and legacy `/api`) from caller-supplied paths while keeping service paths (`/auth/...`, `/shops/...`, etc.).

### 3.2 Auth Transport & Headers

* New JWT claims: `sub`, `email`, `role`, `platform`, `platforms`, `shop_id`, `exp`, `type`. There is **no `version` claim**.
* `POST /auth/refresh` body: `{"refresh_token": "..."}` only (React `tokenManager.ts`, auth schema `RefreshTokenRequest`).
* Refresh response: `{access_token, refresh_token, token_type, expires_in_seconds}`.
* Gateway validates Bearer token itself and injects `x-user-id`, `x-user-email`, `x-user-role`, `x-user-platform` upstream. Business services expect `Authorization` only where auth-service enforces it (`/auth/me`, `/auth/change-password`). The legacy `x-shop-id`, `x-user-id`, `x-user-infos`, `x-session-id` headers are not required by the new backend; however retaining harmless diagnostic headers is unnecessary. **Decision:** send only `Authorization: Bearer <access_token>` and `X-Idempotency-Key` where supplied; no fabricated user-info headers.
* JWT identity hydration: `sub` is user id; `full_name`/`name` claims may be absent, fall back to email local-part / server `user.full_name`.
* `POST /auth/signin` accepts `{platform, email, password?, otp?, shop_id?}`; `POST /auth/signup` accepts `{platform, email, password?, full_name?, phone?, role?}` and returns `dev_generated_password` in development when signup mode is `EMAIL_ONLY`.
* `POST /auth/otp/send` body `{platform, email, purpose: SIGNIN|FORGOT_PASSWORD}`; development response may contain `dev_otp`.
* `POST /auth/forgot-password` body `{platform, email}`; `POST /auth/reset-password` body `{platform, email, otp, new_password}`; `POST /auth/change-password` body `{platform, new_password}` + Bearer.
* Backend has **no token revocation endpoint**; sign-out must only clear local storage.
* Removed legacy endpoints (`/auth/login`, `/auth/login-url`, `/auth/signup-url`, `/auth/callback`, `/auth/poll-status`, `/auth/verify`, `/auth/signin/verify`, `/auth/signup/verify`, `/auth/revoke`) must be deleted from `ApiEndpoints`, interceptor public-path check, `ApiAuthRepository`, auth controller screens and tests.
* Error parsing must handle `detail` as string, list (Pydantic), or object containing `ui_msg`/`prompt_signup`, and top-level `ui_msg`, matching React `errors.ts`.

### 3.3 Auth UI/State Migration

The existing login screen (`lib/features/auth/presentation/screens/login_screen.dart`) is a mock phone-OTP screen (hardcoded `+91 98765 43210` / `123456`) with a browser-DAuth mode. It will be rebuilt around the new backend flow **while keeping the existing layout/style**:

* Sign In: Email + Password (primary), "Sign in with Email OTP" (send OTP → OTP field), Forgot Password (email → OTP + new password).
* Create Account: Full name, email, phone, password (optional hint about dev generated password).
* Displays `dev_otp` / `dev_generated_password` dev hints when returned; surfaces typed API errors.
* Platform config (`GET /auth/platforms/inventq/config`) can drive available modes; failure to load falls back to password + OTP modes without hiding login errors.
* `AuthController` handles session hydration, active shop resolution (`GET /shops/user/{user_id}`), shop switching (`shopScopeEpochProvider` invalidation), profile update propagation, and session-expiry events.

---

## 4. Authoritative Backend Route Map (Gateway `/api/v1`)

| Service | Gateway prefix | Verified routes (summary) |
| :--- | :--- | :--- |
| Authentication | `/api/v1/auth` | `GET/PUT /platforms/{platform}/config`, `POST /signup`, `/signin`, `/otp/send`, `/forgot-password`, `/reset-password`, `/change-password`, `/refresh`, `GET /me` |
| Shop | `/api/v1/shops` | `POST /shops`, `GET /shops`, `GET /shops/user/{user_id}`, `GET /shops/suggest`, `/shops/search`, `GET/PATCH /shops/{shop_id}`, `GET /shops/{shop_id}/with-digital`, `POST /shops/{shop_id}/images`, `GET/PUT /shops/{shop_id}/digital-store`, `POST/GET /shops/{shop_id}/reviews`, `PATCH /shops/{shop_id}/reviews/{review_id}`, `POST/GET /shops/{shop_id}/announcements`, `PATCH /shops/{shop_id}/announcements/{announcement_id}`, `POST /shops/{shop_id}/follow`, `/unfollow`, `GET /shops/{shop_id}/followers` |
| Product | `/api/v1/products` | `POST/GET /products`, `POST /products/bulk-import`, `GET /products/suggest`, `/suggest/all`, `/search`, `/search/all`, `GET /products/shop/{shop_id}`, `POST /products/check`, `POST /products/activate`, `POST /products/{product_id}/images`, `GET/PATCH /products/{product_id}` |
| Inventory | `/api/v1/inventory` | `POST /inventory/stock-in`, `/stock-out`, `/adjust`, `/reserve`, `GET /inventory`, `GET /inventory/shop/{shop_id}`, `GET /inventory/import-status/{shop_id}`, `POST /inventory/import-complete`, `/direct-add`, `/bulk-import`, `GET /inventory/product/{product_id}`, `GET /inventory/{inventory_id}` |
| Stock movements | `/api/v1/stock-movements` | `POST /stock-movements/record`, `/adjust`, `GET /stock-movements`, `GET /stock-movements/shop/{shop_id}`, `GET /stock-movements/{movement_id}` (+ projection routes) |
| Purchase | `/api/v1/purchases` | `POST/GET /purchases`, `GET /purchases/shop/{shop_id}`, `GET/PATCH /purchases/{purchase_id}`, `POST /purchases/{purchase_id}/clear-outstanding`, `/return`, `/cancel`, `GET /purchases/outstanding/summary`, `GET /purchases/payments/supplier/{supplier_id}` |
| Supplier | `/api/v1/suppliers` | `POST/GET /suppliers`, `GET /suppliers/suggest`, `/suggest/all`, `/search`, `/search/all`, `GET /suppliers/shop/{shop_id}`, `GET/PATCH /suppliers/{supplier_id}` |
| Customer | `/api/v1/customers` | `POST/GET /customers`, `GET /customers/suggest`, `/suggest/all`, `/search`, `/search/all`, `GET /customers/shop/{shop_id}`, `GET/PATCH /customers/{customer_id}` |
| Employee | `/api/v1/employees` | `POST/GET /employees`, `GET /employees/suggest`, `/suggest/all`, `/search`, `/search/all`, `GET /employees/shop/{shop_id}`, `GET/PATCH /employees/{employee_id}` |
| Order / POS | `/api/v1/orders` | `POST /orders/carts`, `PUT /orders/carts/{cart_id}/items`, `GET /orders/carts/{cart_id}`, `POST /orders/carts/{cart_id}/checkout`, `GET /orders/outstanding/summary`, `GET /orders/payments/customer/{customer_id}`, `POST /orders/{order_id}/clear-outstanding`, `PATCH /orders/{order_id}/status`, `POST /orders/{order_id}/return-exchange-request`, `/return`, `/exchange`, `GET /orders/returns-exchanges/shop/{shop_id}`, `GET /orders/returns-exchanges/{record_id}`, `GET /orders/{order_id}/returns-exchanges`, `GET /orders`, `GET /orders/shop/{shop_id}`, `GET /orders/{order_id}` |
| Analytics | `/api/v1/analytics` | `POST /analytics/ingest`, `POST /analytics/sync` (safety-disabled in React), `GET /analytics/dashboard`, `/kpi-cards`, `/services/{service_name}` |
| Notification | `/api/v1/notifications` | `POST /notifications/send`, `GET /notifications/shop/{shop_id}`, `PATCH /notifications/{notification_id}/read`, WS `/notifications/ws/{shop_id}` (gateway: `/ws/notifications/{shop_id}`) |
| Utility | `/api/v1/sequences`, `/catalog`, `/activity-logs`, `/custom-fields` | `GET/PUT/POST /sequences/*`, `GET/POST /catalog/*` (shop-categories, product-categories, custom-categories, units, sub-units, validate), `POST /activity-logs`, `/activity-logs/sync`, `GET /activity-logs/shop/{shop_id}`, `POST /custom-fields/definitions`, `GET /custom-fields/definitions/shop/{shop_id}`, `POST /custom-fields/values`, `GET /custom-fields/values/{entity_type}/{entity_id}` |
| Gateway | `/api/v1/health`, `/ws/notifications/{shop_id}` | health only; everything else is prefix-proxied |

Service-level `GET /health`, `/ready`, `/schema/{entity_name}` are not proxied through the gateway route table (only listed in each service's own OpenAPI); schema toggle/read is therefore **not reachable** through the gateway.

---

## 5. Feature-by-Feature Endpoint & Contract Mapping

Legend: **Replace** = legacy path removed, new path used; **Rework** = request/response mapping rewritten; **Unsupported** = no backend route exists, must return explicit 501-style `ApiException` (no HTTP call).

### 5.1 Authentication & Onboarding

| Flutter operation | Current call | New backend call | Status |
| :--- | :--- | :--- | :--- |
| Login | `GET /auth/login-url` → browser + poll `/auth/poll-status` | `POST /auth/signin` `{platform:"inventq", email, password? , otp?, shop_id?}` | Replace + Rework |
| Signup | `GET /auth/signup-url` → callback `/auth/callback` | `POST /auth/signup` `{platform, email, password?, full_name?, phone?, role?}` | Replace + Rework |
| Send OTP | `requestOtp` throws `UnsupportedError` | `POST /auth/otp/send` `{platform:"inventq", email, purpose}` | New |
| Forgot/reset password | none | `POST /auth/forgot-password`, `POST /auth/reset-password` | New |
| Change password | none in repo | `POST /auth/change-password` `{platform, new_password}` + Bearer | New |
| Current user | token/session only | keep session + optionally `GET /auth/me` (new profile method) | Rework |
| Refresh | `POST /auth/refresh` `{refresh_token, version}` | `POST /auth/refresh` `{refresh_token}` | Rework |
| Sign out | `POST /auth/revoke` then clear | clear local storage only | Remove revoke |
| Platform config | none | `GET /auth/platforms/{platform}/config` | New (public) |
| List shops | `GET /shops/by/user/{userId}` | `GET /shops/user/{user_id}?limit=&offset=` | Replace |
| Create shop | `POST /shops` with legacy `business_infos/address` payload + `POST /utilities/shop-categories/{id}` sync | `POST /shops` `ShopCreateRequest` `{name, user_id, city, category, categories, address?, phone?, ...}`; no category-sync call | Rework |
| `/auth/verify`, `/auth/signin/verify`, `/auth/signup/verify` | unused constants | none | Delete |

`ShopModel.toCreatePayload` currently emits `business_infos`/`address`; it must emit the flat `ShopCreateRequest`. `ShopModel.fromJson` should parse the new shop DTO (id, user_id, name, city, category, categories, address, phone, is_active, is_gst_registered, gst_number, has_verified_badge, has_digital_store, timestamps) while preserving backwards-compatible fallbacks for existing local/mock data.

### 5.2 Shops, Settings, Digital Store

| Flutter operation | Current call | New backend call | Status |
| :--- | :--- | :--- | :--- |
| Get shop | `GET /shops/by/{id}` | `GET /shops/{shop_id}` | Replace |
| Get shop + digital | none (digital repo calls `/shops/by/{id}`) | `GET /shops/{shop_id}/with-digital` | Replace |
| Update shop | `PUT /shops` body `{id,...}` | `PATCH /shops/{shop_id}` `ShopUpdateRequest` | Replace + Rework |
| Upload shop images | `POST /shops/upload/images` | `POST /shops/{shop_id}/images` multipart `profile_image`/`banner_image` | Replace + Rework |
| Followers | `GET /shops/followers/shop/{id}` | `GET /shops/{shop_id}/followers` | Replace |
| Request/confirm deletion | `POST /shops/{id}/request-deletion`, `/confirm-deletion` | none in backend | Unsupported |
| Digital store read | `GET /digitalstore/shops/{id}` etc. | `GET /shops/{shop_id}/digital-store` | Replace |
| Digital store upsert | `PUT /shops` with `additional_infos` etc. | `PUT /shops/{shop_id}/digital-store` `DigitalStoreUpsertRequest` | Rework |
| Operating hours | `PUT/DELETE /shops/operating-hours/...`, `POST /shops/{id}/operating-hours` | `PUT /shops/{shop_id}/digital-store` with `working_hours` map (`mon..sun` → `{open_time, close_time, is_closed}`) | Rework |
| Delivery config | `PUT /shops/delivery/{id}`, `POST /shops/{id}/delivery` | only `accepts_online_orders`, `delivery_radius_km` in digital store; extra pickup/delivery slots/charges not in schema | Partial / Unsupported |
| Announcements | `GET/POST/PUT/DELETE /shops/{id}/announcements...` | `GET /shops/{shop_id}/announcements`, `POST /shops/{shop_id}/announcements`, `PATCH /shops/{shop_id}/announcements/{announcement_id}`; delete unsupported | Replace + Partial |
| Reviews | `GET /digitalstore/shops/{id}/reviews(/summary)` | `GET /shops/{shop_id}/reviews` (summary computed client-side from list) | Replace |
| Shop subscriptions | `GET/POST /shops/subscriptions/*` | none in shop-service (React `subscription.ts` throws 501) | Unsupported |
| GST config | `GET/PUT /shops` etc. in settings repo | `PATCH /shops/{shop_id}` (`is_gst_registered`, `gst_number`) | Rework |
| Receipt/invoice template settings | local storage (verify) | local-only in React too | Keep local |
| Printer registry/test print | local store + `POST /printer/network-ping` | printer endpoints not in backend | Local registry; network ping Unsupported |

### 5.3 Products, Categories, Units, Barcode

| Flutter operation | Current call | New backend call | Status |
| :--- | :--- | :--- | :--- |
| List products | `GET /inventories/by/shop/{id}` | `GET /products/shop/{shop_id}?limit=&offset=&channel=&is_online=` | Replace |
| Get product | `GET /inventories/by/id/{shop}/{id}` | `GET /products/{product_id}?shop_id=` | Replace |
| Search/suggest | legacy paths | `GET /products/search?shop_id=&q=...`, `/products/suggest?shop_id=&q=&size=` | Replace |
| Barcode lookup | legacy inventory path | `GET /products/search?shop_id=&q=<barcode>` (barcode lives in product search index; verify live) | Rework |
| Create product | `POST /inventories` | `POST /products` `ProductCreateRequest` (+ `X-Idempotency-Key`) | Rework |
| Update product | `PUT /inventories` | `PATCH /products/{product_id}?shop_id=` `ProductUpdateRequest` | Rework |
| Upload images | `POST /inventories/upload/images` | `POST /products/{product_id}/images?shop_id=&replace=` multipart `files` | Replace + Rework |
| Delete / bulk delete | `DELETE /inventories/{shop}/{id}`, `/bulk-delete` | none (React disables hard deletes) | Unsupported |
| Bulk import | `POST /inventories/bulk-import` | `POST /products/bulk-import` `{shop_id, items}` | Replace + Rework |
| Export | `POST /inventories/export/download` | none | Unsupported (client-side only if needed) |
| Categories | `GET/POST /utilities/shop-categories`, POST sync | `GET/POST /catalog/shop-categories`, `GET /catalog/product-categories`, `POST /catalog/shops/{shop_id}/custom-categories`, `GET /catalog/shops/{shop_id}/...` (check utility service list) | Rework |
| Units | `GET/POST/PUT/DELETE /utilities/shop-units` | `GET/POST /catalog/units`, `POST /catalog/units/{unit_code}/sub-units`; update/delete unsupported | Rework + Partial |
| Custom fields | `/inventories/custom-fields` | `/custom-fields/definitions`, `/definitions/shop/{shop_id}?entity_type=product`, `/values`, `/values/{entity_type}/{entity_id}` | Replace |
| Product name check | `POST /inventories/check-name` | none (use search results) | Rework/Unsupported |

### 5.4 Inventory & Stock Movements

| Flutter operation | Current call | New backend call | Status |
| :--- | :--- | :--- | :--- |
| List inventory | `GET /inventories/by/shop/{id}` | `GET /inventory/shop/{shop_id}?limit=&offset=` (or `/inventory/projection/shop/{shop_id}` for projection view; projection routes are in inventory-service router but **not** in gateway route table — verify) | Replace |
| Get inventory item | `GET /inventories/by/id/{shop}/{id}` | `GET /inventory/{inventory_id}?shop_id=` or `/inventory/product/{product_id}?shop_id=&variant_id=` | Replace |
| Direct add | via product/inventory | `POST /inventory/direct-add` `{shop_id, item: DirectInventoryItemInput}` | Rework |
| Stock in/out | none in inventory repo | `POST /inventory/stock-in` / `stock-out` | Optional |
| List stock movements | `GET /stockmovadj/by/shop/{shopId}` | `GET /stock-movements/shop/{shop_id}?product_id=&source_type=&limit=&offset=` | Replace |
| Get movement | `GET /stockmovadj/by/id/{shop}/{id}` | `GET /stock-movements/{movement_id}?shop_id=` | Replace |
| Submit adjustment | `POST /stockmovadj` body `{shop_id,type:'ADJUSTMENT',...}` | `POST /inventory/adjust` `StockAdjustRequest {shop_id, product_id, variant_id?, delta_qty, batch_name?, serial_numbers?, reason?, ...}` or `POST /stock-movements/adjust` `{shop_id, product_id, variant_id?, delta_qty, reason}` | Rework |
| Adjustment cart | `/stockmovadj/cart/init|reserve|cancel` | none (cart/reserve flows replaced by POS cart API) | Unsupported |
| Inventory summary metrics | client-side over legacy list | derive from `GET /inventory/shop/{shop_id}` | Rework |

### 5.5 Purchases, Purchase Custom Fields, Suppliers

| Flutter operation | Current call | New backend call | Status |
| :--- | :--- | :--- | :--- |
| List purchases | `GET /purchases/by/shop/{shopId}` | `GET /purchases/shop/{shop_id}?limit=&offset=` | Replace |
| Get purchase | `GET /purchases/by/id/{shop}/{id}` | `GET /purchases/{purchase_id}?shop_id=` | Replace |
| By supplier | `GET /purchases/by/supplier/{shop}/{supplier}` | `GET /purchases/shop/{shop_id}` + client filter / `GET /purchases/payments/supplier/{supplier_id}?shop_id=` for payments | Rework |
| Create purchase | `POST /purchases` legacy payload | `POST /purchases` `PurchaseCreateRequest` `{shop_id, supplier_id, invoice_no, invoice_date, gst_type, split_type, transport_charge, other_charge, paid_amount, payment_method, note?, items[]}` (+ idempotency) | Rework |
| Update purchase | `PUT /purchases` | `PATCH /purchases/{purchase_id}?shop_id=` `PurchaseEditRequest` | Rework |
| Cancel | `POST /purchases/cancel` body | `POST /purchases/{purchase_id}/cancel?shop_id=&note=` | Replace |
| Return | `POST /purchases/returns` | `POST /purchases/{purchase_id}/return?shop_id=` `PurchaseReturnRequest` | Rework |
| Record payment | `PUT /purchases/payment`, `POST /customers/outstanding/clear` | `POST /purchases/{purchase_id}/clear-outstanding?shop_id=` `ClearOutstandingRequest` | Rework |
| Purchase orders / GRN / production | `/purchases` legacy payload variants | no standalone PO/GRN/production endpoints (React disables with 501) | Unsupported |
| Purchase custom fields | `/purchase-fields/*` | utility `/custom-fields/definitions` + `/custom-fields/values` with `entity_type:"purchase"` (React `purchaseCustomFields.ts` maps via utility-like API; verify service support) | Rework |
| Supplier list | `GET /suppliers/by/shop/{shopId}` | `GET /suppliers/shop/{shop_id}?limit=&offset=` | Replace |
| Supplier get/create/update | `/suppliers/by/{shop}/{id}`, `POST/PUT /suppliers` | `GET/PATCH /suppliers/{supplier_id}?shop_id=`, `POST /suppliers` `SupplierCreateRequest` | Replace + Rework |
| Supplier delete/bulk | `DELETE /suppliers/{shop}/{id}`, `/bulk-delete` | none | Unsupported (or PATCH `is_active:false` where UI allows deactivation) |
| Supplier payment/history | `/purchases/stats/supplier/...`, `/suppliers/cleared-history/...`, `PUT /suppliers/outstanding` | `GET /purchases/payments/supplier/{supplier_id}?shop_id=`, `GET /purchases/shop/{shop_id}` filter, `POST /purchases/{purchase_id}/clear-outstanding` | Rework |
| Supplier custom fields | `/suppliers/custom-fields/*` | utility `/custom-fields/*` with `entity_type:"supplier"` | Rework |

### 5.6 Customers & Employees / RBAC

| Flutter operation | Current call | New backend call | Status |
| :--- | :--- | :--- | :--- |
| List customers | `GET /customers/by/shop/{shopId}` | `GET /customers/shop/{shop_id}?limit=&offset=` | Replace |
| Get customer | `GET /customers/by/id/{shop}/{id}` | `GET /customers/{customer_id}?shop_id=` | Replace |
| Create/update | `POST /customers`, `PUT /customers` legacy nested payload | `POST /customers` `CustomerCreateRequest` (`full_name`, `city` required), `PATCH /customers/{id}?shop_id=` `CustomerUpdateRequest` | Rework |
| Delete/bulk/import | `DELETE /customers/{shop}/{id}`, `/bulk-delete`, `/bulk` | none | Unsupported |
| Customer orders | `GET /orders/by/customer/{shop}/{customer}` | `GET /orders/shop/{shop_id}` + filter by `customer_id` (or check order service query params) | Rework |
| Payment history/collection | `GET /customers/cleared-histories/...`, `POST /customers/outstanding/clear`, `/outstanding/add` | `GET /orders/payments/customer/{customer_id}?shop_id=`, `POST /orders/{order_id}/clear-outstanding?shop_id=` `ClearOrderOutstandingRequest` | Rework |
| Customer custom fields | `/customers/custom-fields/*` | utility `/custom-fields/*` entity_type `customer` | Rework |
| List employees | `GET /employees/by/shop/{shopId}` | `GET /employees/shop/{shop_id}?limit=&offset=` | Replace |
| Get/create/update employee | `/employees/by/...`, `POST /employees`, `PUT /employees` | `GET/PATCH /employees/{employee_id}?shop_id=`, `POST /employees` `EmployeeCreateRequest` | Replace + Rework |
| Delete/bulk/verify/resend | legacy `/employees/...` | none | Unsupported (soft deactivate via PATCH `is_active:false` where appropriate) |
| Allowed modules/RBAC | `GET /employees/modules/allowed` | none; React `rbac.ts` holds client-side role→module matrix | Local static matrix (port React rbac.ts) |
| Employee seat quota | `GET /shops/subscriptions/current/{shopId}` | none | Unsupported / derive local count (no subscription quota in new backend) |

### 5.7 Billing/POS, Orders, Sales, Returns & Exchanges

| Flutter operation | Current call | New backend call | Status |
| :--- | :--- | :--- | :--- |
| Cart init/add/remove/cancel | `/cart/init|add|remove|cancel` | `POST /orders/carts` `CartCreateRequest {shop_id, channel, customer_id?}`; `PUT /orders/carts/{cart_id}/items?shop_id=` `CartItemUpsertRequest {product_id, variant_id?, qty, batch_name?, serial_numbers?}`; `GET /orders/carts/{cart_id}?shop_id=`; remove item = upsert qty 0; no cancel endpoint | Rework |
| Checkout / confirm order | `POST /orders` legacy + `/cart/add` reserve sync | `POST /orders/carts/{cart_id}/checkout?shop_id=` `CartCheckoutRequest {customer_id?, payment_splits?, note?}` + `X-Idempotency-Key` → returns order DTO | Rework |
| Sales/orders list | `GET /orders/{shopId}` (sales repo) | `GET /orders/shop/{shop_id}?limit=&offset=&channel=` | Replace |
| Sale/order detail | `GET /orders/{shopId}/{id}` | `GET /orders/{order_id}?shop_id=` | Replace |
| Order status update / verify delivery | `PUT /orders/status`, `POST /orders/verify-delivery` | `PATCH /orders/{order_id}/status?shop_id=` `{status, delivery_otp?, note?}` | Replace + Rework |
| Verify delivery public | legacy verify-delivery | none | Unsupported |
| Online return/exchange request | `POST /orders/returns/request` | `POST /orders/{order_id}/return-exchange-request?shop_id=` `{request_type, reason, items[{order_item_id, return_qty, serial_numbers?}]}` | Rework |
| List return requests | `GET /orders/return-requests/{shopId}` | `GET /orders/returns-exchanges/shop/{shop_id}?record_type=&limit=&offset=` | Replace |
| Return request detail/status | `/return-requests/...` GET/PATCH | `GET /orders/returns-exchanges/{record_id}?shop_id=`; status update endpoint absent | Partial |
| Process sale return/exchange | `POST /returns`, `POST /exchanges` legacy payloads | `POST /orders/{order_id}/return?shop_id=` `OrderReturnRequest`, `POST /orders/{order_id}/exchange?shop_id=` `OrderExchangeRequest` | Rework |
| Outstanding summary | none | `GET /orders/outstanding/summary?shop_id=` | Optional |

### 5.8 Dashboard / Analytics / Notifications

| Flutter operation | Current call | New backend call | Status |
| :--- | :--- | :--- | :--- |
| Dashboard data | `GET /analytics-dashboard/...` legacy multiples | `GET /analytics/dashboard?shop_id=&start_date=&end_date=&include_gst=`, `GET /analytics/kpi-cards?...`, `GET /analytics/services/{service_name}?...`; map backend response via `mapBackendAnalyticsToUnifiedDashboard` equivalent | Rework |
| Sync dashboard | `POST /analytics-dashboard/sync` | `POST /analytics/sync?shop_id=` exists but is **safety-disabled in React** due to data-integrity issue (Phase 7.7.2) | Disabled with explicit message |
| Ingest event | none | `POST /analytics/ingest` | Optional |
| Notification list | `GET /notifications/?user_id=...` | `GET /notifications/shop/{shop_id}?recipient_id=&unread_only=&limit=` | Replace |
| Mark read | `PATCH /notifications/{id}/read` | `PATCH /notifications/{id}/read?shop_id=` | Replace |
| Mark all read | `PATCH /notifications/read-all` | none (iterate unread items PATCH individually) | Rework |
| Delete/clear all | `DELETE /notifications/{id}`, `/clear-all` | none | Unsupported |
| Send notification | `POST /notifications/send` legacy fields | `POST /notifications/send` `SendNotificationRequest {shop_id, recipient_id?, recipient_email?, event_type?, channel?, title, user_message, detailed_content?}` | Rework |
| WebSocket | not implemented / polling | gateway `/ws/notifications/{shop_id}` (optional) | Optional |

### 5.9 Utility Service, Custom Fields, Activity Logs, Settings Catalog

| Flutter operation | Current call | New backend call | Status |
| :--- | :--- | :--- | :--- |
| Shop prefix / ID config | `GET /utilities/shop-id-config/{shopId}`, `POST /utilities/shop-id-config` | `GET /sequences/shop/{shop_id}`, `PUT /sequences/prefixes/{service_name}`, `POST /sequences/init-shop`, `POST /sequences/next` | Rework |
| Shop categories | `GET/POST/PUT/DELETE /utilities/shop-categories` | `GET/POST /catalog/shop-categories`, `GET/POST /catalog/product-categories`, `POST /catalog/shops/{shop_id}/custom-categories`, `POST /catalog/validate-shop-categories` | Rework |
| Predefined categories | `GET /utilities/shop-categories/predefined` | none | Unsupported / static list |
| Units | `GET/POST/PUT/DELETE /utilities/shop-units` | `GET/POST /catalog/units`, `POST /catalog/units/{unit_code}/sub-units` | Rework |
| Shop UI IDs | `GET /utilities/shop-ui-ids` | none (ID prefixes via `/sequences`) | Unsupported |
| Upload assets | `POST /utilities/upload/assets` | none (images go through shop/product upload routes) | Unsupported |
| Activity logs | `GET /utilities/activity-logs/{shopId}` | `GET /activity-logs/shop/{shop_id}?service_name=&...&limit=&offset=` | Replace |
| Custom field definitions | `POST/PUT/DELETE /utilities/custom-field...` (legacy) | `POST /custom-fields/definitions`, `GET /custom-fields/definitions/shop/{shop_id}?entity_type=`; update/delete unsupported | Rework |
| Custom field values | legacy endpoints | `POST /custom-fields/values`, `GET /custom-fields/values/{entity_type}/{entity_id}?shop_id=` | Rework |
| Subscriptions/Razorpay | `/shops/subscriptions/*` | none | Unsupported |

---

## 6. Contract & Payload Gaps / Legacy Features Without Backend Support

| Area | Gap | Handling decision |
| :--- | :--- | :--- |
| Auth | `version` claim does not exist; legacy DAuth endpoints/callback absent | Rework refresh body; remove legacy endpoints |
| Products | No DELETE/bulk-delete, no server export, no `/products/check-name`, no hard image delete | 501 `NotSupported` for delete/export; image replace via upload `replace=true`; SKU/name checks done via search when possible |
| Inventory | No `/stockmovadj`; no adjustment cart; no `/inventories/export`; stock adjustment requires `product_id` + `delta_qty` | Rework to `/stock-movements` and `/inventory/adjust`; remove cart adjustment APIs |
| Purchases | No PO/GRN/Production standalone endpoints; no hard delete; no purchase custom-field entity fields in OpenAPI (utility service is authoritative) | 501 for PO/GRN/Production; soft-cancel via `/purchases/{id}/cancel`; custom fields through utility service if entity type accepted (verify live) |
| Customers/Suppliers/Employees | No DELETE or bulk endpoints; no verify/resend employee invite; no bulk customer import | 501 for delete/bulk/verify/resend; use PATCH `is_active:false` only if UI action is "deactivate"; custom fields via utility service |
| Orders | No `cart/cancel`; no public delivery verification; no return-request status update | No cancel; verify delivery via `PATCH /orders/{id}/status` with `delivery_otp` when DELIVERED; return request list/detail read-only |
| Analytics | Sync is intentionally disabled (React safety notice, Phase 7.7.2) despite route existing; legacy `/analytics-dashboard/*`/`/analytics/prodinv*` not in new service | Use dashboard/kpi/services endpoints; sync throws explicit disabled message |
| Notifications | No delete/clear-all/list-all-by-user; mark-all-read must iterate PATCH | Iterate unread items for mark-all; 501 delete/clear |
| Settings | Subscriptions, deletion, predefined categories, printer ping, upload assets, shop UI IDs unsupported | 501 or local-only per feature |
| Digital Store | No standalone operating-hours/delivery-pickup endpoints; hours are `working_hours` inside digital store; delivery slots/charges absent | Rewrite hours via digital store PUT; unsupported fields documented/ignored with explicit error on dedicated calls |

---

## 7. Milestone Implementation Plan

| Milestone | Scope | Exit criteria |
| :--- | :--- | :--- |
| **M0 — Analysis** | This document; baseline logs | Analysis reviewed; no code changed yet |
| **M1 — Core & Auth** | `ApiConfig`/base URL `/api/v1`, `normalizeEndpoint`, `ApiEndpoints` rewrite, `ApiErrorParser` `ui_msg`, `AuthContextInterceptor` (headers, public paths, refresh body), `JwtHelper`, `TokenStorage`, `ApiAuthRepository`, `AuthRepository` interface/mock, `AuthController`, login screen email/password/OTP/forgot/signup, auth unit tests | Login/signup/OTP/refresh logic wired to new auth endpoints; auth tests updated; `flutter analyze` clean |
| **M2 — Shops, Settings, Digital Store** | Shop endpoints/model payloads; settings repo (GST, profile, images, followers, categories, units, prefixes, custom fields, activity logs, deletion/printers unsupported); digital store repo (digital-store, hours, announcements, reviews, product visibility) | All shop/settings/digital live calls hit verified routes; unsupported calls throw 501; tests updated |
| **M3 — Products, Inventory, Stock Movements** | Product repo (products CRUD/list/search/images/bulk import; unsupported delete/export), Inventory repo (`/inventory/*`, `/stock-movements/*`), custom fields via utility service, catalog helpers | Product/inventory/stock repo live calls verified; tests updated |
| **M4 — Purchases & Suppliers** | Purchase repo (create/edit/cancel/return/clear-outstanding, payment history, custom fields, PO/GRN/production 501), Supplier repo (CRUD, payments, custom fields, delete 501), mapping to new DTO shapes | Purchase/supplier live calls verified; tests updated |
| **M5 — Customers & Employees/RBAC** | Customer repo (CRUD, orders/payments/clear outstanding via order service, custom fields, unsupported delete/bulk/import), Employee repo (CRUD, local RBAC matrix, quota handling), tests | Customer/employee live calls verified; tests updated |
| **M6 — Billing/POS, Orders, Sales, Returns/Exchanges** | Billing repo rewritten to cart API (`POST /orders/carts`, `PUT items`, `POST checkout`), Orders/Sales repos (orders list/detail/status/returns), Returns/Exchanges mapping to new order endpoints | POS cart/checkout flows operate against new backend; tests updated |
| **M7 — Analytics/Dashboard, Notifications** | Dashboard repo to `/analytics/*` with unified mapping; sync disabled notice; Notification repo (`/notifications/shop`, mark read, send, mark-all iteration, delete unsupported) | Dashboard/notifications live calls verified; tests updated |
| **M8 — Cleanup, Mock Audit, Docs & Live Verification** | Remove dead endpoints/constants/legacy flow code; ensure providers select live repos when `USE_MOCK_DATA=false`; remove any silent fallback; update tests; run `flutter analyze`, `flutter test`; start backend; live dev smoke; build release APK; final report | Analyze clean, tests pass, live smoke recorded, release APK built, final report written |

---

## 8. Verification Strategy

1. **Static:** `flutter analyze` (zero issues); `grep` for legacy paths (`/auth/login-url`, `/inventories/by`, `/stockmovadj`, `/utilities/`, `/analytics-dashboard`, `/shops/by/`, `/shops/subscriptions`, `/printer/`) must find none in live code (only in docs/history).
2. **Unit tests:** update API repository tests to assert new paths/payloads and unsupported-operation errors; keep model/provider/UI tests passing.
3. **Contract tests (live backend):** with gateway on `http://127.0.0.1:8080/api/v1`:
   * health, auth signup/signin, `/auth/me`, refresh;
   * shop list/create/get/patch, digital store get/put;
   * product create/list/get/patch, catalog, inventory list, stock movement adjust/list;
   * purchase create/list/edit, supplier/customer/employee CRUD;
   * cart create → item upsert → get → checkout; order list/detail/status/return/exchange;
   * analytics dashboard/kpi/services;
   * notifications list/send/mark-read;
   * utility custom fields/activity logs/sequences/catalog.
4. **Environment checks:** `flutter run --dart-define=APP_ENV=dev --dart-define=USE_MOCK_DATA=false` and `--dart-define=APP_ENV=prod ...` compile/run; `flutter build apk --release --dart-define=APP_ENV=prod --dart-define=USE_MOCK_DATA=false`.
5. **Security:** no tokens in SharedPreferences/logs; only `flutter_secure_storage`.

---

## 9. Risks, Assumptions & Open Discrepancies

* **Gateway route coverage:** inventory/stock-movement/purchase/order projection routes exist in service OpenAPI but not in the gateway route table; Flutter must not call them.
* **Utility service custom fields:** OpenAPI in `docs/new-backend-openapi.yaml` was generated before utility-service was added to the workspace; the service router (`inventq-utility-service/app/api/v1/*.py`) and gateway route table are authoritative for `/custom-fields`, `/catalog`, `/sequences`, `/activity-logs`. Update semantics (PATCH/DELETE) are absent in the router and therefore unsupported.
* **Purchase custom fields:** React keeps a `/purchase-fields` constant; backend gateway has no `/purchase-fields` route. Migration maps purchase custom fields to `/custom-fields` with `entity_type="purchase"` if the utility service accepts that entity type; otherwise surfaces unsupported. (To be verified live.)
* **Analytics sync:** route exists but React intentionally disables it. Flutter will mirror the safety gate and document the mismatch.
* **Inventory/product projections:** not routed via gateway; use primary list/detail routes.
* **Response envelopes:** service responses use `{count, items}` or raw DTOs; repository parsing must handle both without relying on legacy `{data: {datas: ...}}` shapes.
* **Local/mock mode:** retained for demo (`USE_MOCK_DATA=true` default) and tests, but live mode never falls back to mocks.
