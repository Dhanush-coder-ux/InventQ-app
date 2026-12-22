# M4 API Migration Analysis — Suppliers & Purchases

Date: 2026-12-17
Scope: `mobile_app` only. React `market-place` and backend services are read-only references.
Authority: backend source/OpenAPI > React reference > existing Flutter code.

## 1. Sources inspected

Backend
- `inventq-supplier-service/app/api/v1/suppliers.py`, `app/schemas/entities.py`
- `inventq-purchase-service/app/api/v1/purchases.py`, `app/api/v1/projections.py`, `app/schemas/purchase.py`, `app/services/purchase_service.py`
- `inventq-utility-service/app/api/v1/custom_fields.py` (supplier custom fields)
- Gateway: all services under `/api/v1`.

React
- `src/services/api/supplier.ts`, `purchase.ts`
- `src/features/supplier`, `src/features/purchase`

Flutter
- `lib/features/suppliers/data/{repositories/api_supplier_repository.dart, mappers/supplier_dto_mapper.dart, models/*}`
- `lib/features/purchases/data/{repositories/api_purchase_repository.dart, mappers/purchase_dto_mapper.dart, models/*}`
- `lib/features/suppliers/presentation/widgets/supplier_record_payment_sheet.dart`

## 2. Supplier Service contract (`/suppliers`)

| Method | Path | Notes |
|---|---|---|
| GET | `/suppliers/shop/{shop_id}` | `limit` 1..200, `offset`; `{shop_id,count,items}` |
| GET | `/suppliers/{supplier_id}?shop_id=` | Detail |
| POST | `/suppliers` | Create; `X-Idempotency-Key`; returns record |
| PATCH | `/suppliers/{supplier_id}?shop_id=` | Partial update |
| GET | `/suppliers/search?shop_id=&q=&city=&category=&only_active=&limit=` | Elasticsearch |
| GET | `/suppliers/suggest?shop_id=&q=&size=` | Autocomplete |
| DELETE | *(none)* | Deletion unsupported → deactivate via PATCH `is_active:false` |

`SupplierCreateRequest`: `shop_id`, `name`, `city` (required), `category` (default `general`), `phone`, `email`, `contact_person_name`, `contact_person_phone`, `contact_person_email`, `internal_notes`, `gst_number`, `address`, `rating`, `has_outstanding`, `is_active`.
Validation: supplier `phone` or `email` mandatory; if `contact_person_name` is set then contact person phone or email is mandatory.
`SupplierUpdateRequest`: all fields optional (`name`, `city`, `category`, `phone`, `email`, `rating`, `is_active`, extras allowed).

Outstanding:
- The supplier record exposes only `has_outstanding` (bool); there is no balance amount endpoint.
- Authoritative outstanding / payment history lives in `inventq-purchase-service`:
  - `GET /purchases/outstanding/summary?shop_id=`
  - `GET /purchases/payments/supplier/{supplier_id}?shop_id=`
  - `POST /purchases/{purchase_id}/clear-outstanding?shop_id=`

## 3. Purchase Service contract (`/purchases`)

| Method | Path | Notes |
|---|---|---|
| GET | `/purchases/shop/{shop_id}` | `limit` 1..200, `offset`; `{shop_id,count,items}` |
| GET | `/purchases/{purchase_id}?shop_id=` | Detail + items + payment histories |
| POST | `/purchases` | Create; `X-Idempotency-Key` |
| PATCH | `/purchases/{purchase_id}?shop_id=` | Edit (reconciles inventory & totals) |
| POST | `/purchases/{purchase_id}/cancel?shop_id=` | Reverses stock & outstanding |
| POST | `/purchases/{purchase_id}/return?shop_id=` | Return items, adjust inventory/outstanding |
| POST | `/purchases/{purchase_id}/clear-outstanding?shop_id=` | Record payment |
| GET | `/purchases/outstanding/summary?shop_id=` | Shop outstanding totals |
| GET | `/purchases/payments/supplier/{supplier_id}?shop_id=` | Payment history |
| DELETE | *(none)* | No purchase deletion |

`PurchaseCreateRequest`: `shop_id`, `supplier_id`, `invoice_no`, `invoice_date`, `gst_type` (`INCLUSIVE|EXCLUSIVE`), `split_type` (`UNIT|VALUE|QTY|EQUAL`), `transport_charge`, `other_charge`, `paid_amount`, `payment_method` (`NONE|CASH|UPI|BANK|CARD|ON_CREDIT`), `note`, `items`.
`PurchaseItemInput`: `product_id`, `variant_id?`, `qty` (>0), `buy_price`, `offline_sell_price`, `offline_rop`, `storage_location?`, `batches[]`, `serial_numbers[]`.
`PurchaseEditRequest`: `invoice_date`, `gst_type`, `split_type`, charges, `paid_amount`, `payment_method`, `note`, `items`.
`PurchaseReturnRequest`: `items[{product_id, variant_id?, return_qty, batch_name?, serial_numbers[]}]`, `refund_amount`, `payment_method`, `note`.
`ClearOutstandingRequest`: `amount` (>0), `payment_method`, `note`.

Response (`_serialize_purchase`): `id`, `ui_id`, `shop_id`, `supplier_id`, `invoice_no`, `invoice_date`, `gst_type`, `split_type`, `transport_charge`, `other_charge`, `subtotal_amount`, `total_gst_amount`, `grand_total`, `paid_amount`, `remaining_amount`, `payment_status` (`PAID|PARTIAL|UNPAID`), `status` (`COMPLETED|CANCELLED`), `notes`, `items[]`, `payment_histories[]`, `created_at`, `updated_at`.

## 4. React → Flutter mapping

### Suppliers
| Flutter method | React | New backend call | Status |
|---|---|---|---|
| `getSuppliers` | `supplierApi.getByShop` + client filters | `GET /suppliers/shop/{id}` (+ purchases for stats) | Supported |
| `getSupplierById` | `supplierApi.getById` + purchase stats + payments | `GET /suppliers/{id}` + `GET /purchases/shop/{id}` + custom-field values | Supported |
| `createSupplier` | `supplierApi.createSupplier` | `POST /suppliers` | Supported |
| `updateSupplier` | `supplierApi.updateSupplier` | `PATCH /suppliers/{id}` | Supported |
| `deleteSupplier` / `bulkDeleteSuppliers` | explicit unsupported | none | **501** |
| `bulkImportSuppliers` | client loop | repeated `POST /suppliers` | Supported |
| `updateOutstanding` | `supplierApi.updateOutstanding` unsupported; `clearPurchaseOutstanding` | `POST /purchases/{id}/clear-outstanding` when a purchase id is given | Supported (invoice-scoped) |
| `applyPurchaseBalanceDelta` | server-maintained | no-op | Server-owned |
| `getSupplierLedger` | `supplierApi.getSupplierPayments` | `GET /purchases/payments/supplier/{id}` | Supported |
| `appendLedgerEntry` | server-generated | no-op / 501 for direct balance edits | Server-owned |
| custom field definition/value methods | utility adapter | `/custom-fields/definitions` & `/values` (`entity_type=supplier`) | Supported (no edit/delete) |

### Purchases
| Flutter method | React | New backend call | Status |
|---|---|---|---|
| `getPurchases` | purchase list | `GET /purchases/shop/{id}` + client filters | Supported |
| `getPurchaseById` | purchase detail | `GET /purchases/{id}` | Supported |
| `getPurchasesBySupplier` | filter shop list | shop list filtered client-side | Supported |
| `createDirectPurchase` | purchase create | `POST /purchases` | Supported |
| `updateDirectPurchase` | purchase edit | `PATCH /purchases/{id}` | Supported |
| `cancelPurchase` | cancel | `POST /purchases/{id}/cancel` | Supported |
| `recordPayment` | clear outstanding | `POST /purchases/{id}/clear-outstanding` | Supported |
| `createPurchaseReturn` | return | `POST /purchases/{id}/return` | Supported |
| `deleteDraftPurchase` | no delete route | local draft removal, else **501** | Partially supported |
| `createPurchaseOrder` / `updatePurchaseOrder` / `receiveGoodsReceipt` / `createProductionEntry` | no PO/production entity in backend | none | **501** |
| `getPurchaseOrders` | no PO entity | returns empty list | Unsupported (truthful empty) |
| purchase custom fields | utility has no `purchase` entity type | none | **501** (read returns empty) |

## 5. Purchase → inventory workflow (verified in backend source)

- `POST /purchases` performs inventory stock-in, activates tracked products, records payment history, updates supplier outstanding and the purchase projection. The client must **not** call stock-in again → prevents duplicate stock movements.
- `PATCH /purchases/{id}` reconciles inventory deltas and totals.
- `POST /purchases/{id}/cancel` reverses stocked-in quantities.
- `POST /purchases/{id}/return` deducts returned quantities.
- `POST /purchases/{id}/clear-outstanding` records payment history and refreshes outstanding.

## 6. Shop isolation

Every call carries the active shop id: path (`/shop/{shop_id}`), query (`shop_id`) or body (`shop_id`). Repositories reject an empty/`string` shop id. Enrichment lookups (`/suppliers/shop/{id}`, `/products/shop/{id}`) are scoped to the same shop.

## 7. Planned Flutter changes

- `supplier_dto_mapper.dart`: flat supplier parsing (city/category/contact/notes/GST/address), flat write payload, payment-history ledger fields.
- `api_supplier_repository.dart`: supplier CRUD, purchase-derived stats, payment history, custom fields via utility, explicit 501s.
- `purchase_dto_mapper.dart`: flat purchase record/items parsing and create/edit payloads.
- `api_purchase_repository.dart`: purchase list/detail/create/edit/cancel/payment/return, 501s for PO/production/custom fields.
- `supplier_record_payment_sheet.dart`: single payment path (Purchase Service) to avoid double-clearing.
- Tests for both features plus cross-feature regression.

## 8. Verification plan

1. `flutter analyze`.
2. Supplier + purchase unit/repository tests.
3. M2/M3 regression suites.
4. Full `flutter test` (the 3 dashboard/analytics failures remain tracked for M7).
5. Live Gateway smoke: supplier CRUD, purchase create (stock-in), inventory delta, payment, return, cancel, no duplicate movements.
