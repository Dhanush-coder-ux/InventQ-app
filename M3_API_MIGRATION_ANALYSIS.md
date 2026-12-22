# M3 API Migration Analysis — Products, Categories, Inventory, Stock Movements

Date: 2026-12-17
Scope: `mobile_app` only (React `market-place` and backend services are read-only references).
Authority order: backend source/OpenAPI > React reference > existing Flutter code.

## 1. Sources inspected

Backend
- `inventq-product-service/app/api/v1/products.py`, `app/schemas/entities.py`, `app/services/product_service.py`, `app/services/media_service.py`
- `inventq-inventory-service/app/api/v1/inventory.py`, `app/api/v1/projections.py`, `app/schemas/inventory.py`, `app/services/inventory_service.py`, `app/services/projection_service.py`
- `inventq-stockmovement-service/app/api/v1/movements.py`, `app/api/v1/projections.py`, `app/schemas/movement.py`, `app/services/movement_service.py`
- `inventq-utility-service/app/api/v1/catalog.py` (categories/units, already integrated in M2)
- `inventq-gateway` routing: all services under `/api/v1`.

React reference
- `src/services/api/product.ts`, `inventory.ts`, `stockMovements.ts`, `stockMovAdj.ts`
- `src/features/product/pages/ProductForm.tsx`

Flutter
- `lib/features/products/data/{repositories/api_product_repository.dart, mappers/product_dto_mapper.dart, models/product_model.dart, models/product_filter.dart}`
- `lib/features/inventory/data/{repositories/api_inventory_repository.dart, mappers/inventory_dto_mapper.dart, models/*}`
- `lib/core/constants/api_endpoints.dart`, `lib/core/network/api_client.dart`

## 2. Backend contract (authoritative)

### 2.1 Product Service (`/products`)
| Method | Path | Notes |
|---|---|---|
| GET | `/products/shop/{shop_id}` | List; query `channel`, `is_online`, `limit` (1..200, default 50), `offset`. Returns `{shop_id, count, items:[...]}` |
| GET | `/products/{product_id}?shop_id=` | Detail incl. `variants`; `image_urls` attached |
| POST | `/products` | Create; `X-Idempotency-Key` supported. Body = `ProductCreateRequest` |
| PATCH | `/products/{product_id}?shop_id=` | Partial update. No `variants` field |
| POST | `/products/{product_id}/images?shop_id=&replace=` | Multipart `files` (1..3) |
| POST | `/products/bulk-import` | `{shop_id, items:[...]}` |
| GET | `/products/search?shop_id=&q=&...` | Elasticsearch search |
| GET | `/products/suggest?shop_id=&q=&...` | Elasticsearch suggest |
| POST | `/products/activate` | `{product_id}` saga step |
| POST | `/products/check` | `{product_id}` saga step |
| DELETE | *(none)* | Product deletion unsupported |

`ProductCreateRequest` (flat): `name`, `brand`, `shop_id`, `category` (code), `unit` (code), `description`, `mrp`, `buy_price`, `sell_price`, `cost_to_make`, `rop`, `storage_location`, `gst_percent`, `discount_type` (`PERCENT|AMOUNT`), `discount_value`, `online_discount_type`, `online_discount_value`, `product_type` (`SIMPLE|VARIANT`), `is_batch_tracked`, `is_serial_tracked`, `is_online`, `have_tracking`, `is_active`, `variants`.
`extra="allow"`: `sku`, `barcode`, `image_paths`, `ui_id`, `legacy_hsn_code`.
Server rules: `mrp` and numeric `gst_percent` required for SIMPLE; `buy_price`/`cost_to_make` rejected when `have_tracking=true`; tracked products are forced inactive until stock exists; barcode/SKU are auto-generated; VARIANT requires variants and moves prices/barcode/SKU to variants.

### 2.2 Inventory Service (`/inventory`)
| Method | Path | Notes |
|---|---|---|
| GET | `/inventory/shop/{shop_id}` | `{shop_id,count,items}`; item has `product_id`, `variant_id`, `stock_qty`, `available_qty`, prices, ROP, storage, batches, serials |
| GET | `/inventory/product/{product_id}?shop_id=&variant_id=` | Full product stock (variants/batches/serials) |
| GET | `/inventory/{inventory_id}?shop_id=` | Single item |
| POST | `/inventory/stock-in` | Opening/purchase stock; batches, serials, prices |
| POST | `/inventory/stock-out` | Deduct stock |
| POST | `/inventory/adjust` | `{shop_id, product_id, variant_id?, delta_qty, reason?, emit_movement?}` |
| POST | `/inventory/reserve` | saga reserve/release |
| POST | `/inventory/initialize-pricing` | 0-stock pricing init |
| POST | `/inventory/direct-add` | Product + opening stock in one call |
| POST | `/inventory/bulk-import` | Product + opening stock list |
| GET | `/inventory/import-status/{shop_id}` | import lock |
| POST | `/inventory/import-complete?shop_id=` | lock imports |
| GET | `/inventory/projection/shop/{shop_id}` | Enriched Product+Inventory projection (Mongo/ES) |
| GET | `/inventory/projection/{inventory_id}?shop_id=` | Single projection |
| GET | `/inventory/projection/search` / `suggest` | Enriched search |
| DELETE | *(none for inventory items)* | Unsupported |

### 2.3 Stock Movement Service (`/stock-movements`)
| Method | Path | Notes |
|---|---|---|
| GET | `/stock-movements/shop/{shop_id}` | Query `product_id`, `source_type`, `source_id`, `limit` 1..200, `offset`; returns `{shop_id,count,items}` |
| GET | `/stock-movements/{movement_id}?shop_id=` | Detail |
| POST | `/stock-movements/adjust` | `{shop_id, product_id, variant_id?, delta_qty, reason(2..300)}`; `X-Idempotency-Key` |
| POST | `/stock-movements/record` | Internal ledger entry |
| GET | `/stock-movements/projection/shop/{shop_id}` etc. | Enriched projections |

Movement record: `{id, ui_id, shop_id, product_id, variant_id, inventory_id, source_type, source_id, before_qty, change_qty, after_qty, reason, created_at}`.

## 3. React → Flutter method mapping

| Flutter method | React reference | New backend call | Status |
|---|---|---|---|
| `getProducts` | `productApi.listByShop` + `inventoryApi.listByShop` | `GET /products/shop/{id}` + `GET /inventory/shop/{id}` (merge) | Supported |
| `getProductById` | `productApi.getById` + `inventoryApi.getByProduct` | `GET /products/{id}` + `GET /inventory/product/{id}` | Supported |
| `getProductByBarcode` | `productApi.search` | `GET /products/search?q=` (fallback list) | Supported |
| `getCategories` / `getUnits` | `utilityApi.listProductCategories/listUnits` | `/catalog/product-categories`, `/catalog/units` | Supported (M2 endpoints) |
| `getBrands` | client-side | derive from products | Supported |
| `createProduct` | `productApi.create` | `POST /products` (+ `stock-in`/`activate` for opening stock) | Supported |
| `updateProduct` | `productApi.update` | `PATCH /products/{id}` | Supported |
| `deleteProduct` / `bulkDeleteProducts` | none | none | **Unsupported → 501** |
| `exportProducts` | `inventoryApi.exportProducts` | no export route in backend | **Unsupported → 501** |
| `getProductNames` | client-side | derive from list | Supported |
| `bulkImportProducts` | `productApi.bulkImport` / `inventoryApi.bulkImport` | `POST /inventory/bulk-import` | Supported |
| `checkSkuAvailable` / `checkProductNameAvailable` | client-side | client-side | Supported |
| `uploadProductImages` | `productApi.uploadImages` | `POST /products/{id}/images` | Supported |
| `deleteProductImages` | none (React warns to replace) | none | **Unsupported → 501** |
| `getProductCustomFieldValues` / `upsert...` | `utilityApi` custom field values | `GET/POST /custom-fields/values` | Supported |
| `getStockItems` | `inventoryApi.listProjections` | `GET /inventory/projection/shop/{id}` (fallback product+inventory merge) | Supported |
| `getStockItemById` | `inventoryApi.getProjectionById` | `GET /inventory/product/{id}` + product | Supported |
| `getStockMovements` | `stockMovementsApi.listByShop` | `GET /stock-movements/shop/{id}` | Supported |
| `getStockMovementById` | `stockMovementsApi.getById` | `GET /stock-movements/{id}?shop_id=` | Supported |
| `getInventorySummaryMetrics` | client-side | derive from stock items | Supported |
| `submitStockAdjustment` | `stockMovAdjApi.createStockMovAdj` | `POST /stock-movements/adjust` (per line) | Supported |
| `recordPurchaseStockMovement` | none | no-op by design (Purchase Service owns stock-in) | Unchanged |

## 4. Categories

Product categories and units are global/utility catalog resources already integrated in M2 through `ApiSettingsRepository`:
- `GET /catalog/product-categories?shop_id=`
- `POST /catalog/shops/{shop_id}/custom-categories`
- `GET /catalog/units`, `POST /catalog/units`, `POST /catalog/units/{code}/sub-units`
- Category/unit update & delete have no backend routes → explicit 501 (documented in M2).
M3 therefore only rewires the product repository to consume the same catalog endpoints (no duplicate category API).

## 5. Shop isolation

Every product/inventory/stock-movement call carries the active shop id:
- path segment (`/shop/{shop_id}`) for lists,
- query `shop_id` for detail/update/images,
- body `shop_id` for writes.
The repository resolves it via `_shopIdGetter()` and rejects empty/`string` values. The multi-shop maps in the digital store/settings repos remain keyed by shop.

## 6. Unsupported operations (explicit, no HTTP call)

- Product delete / bulk delete (no route).
- Product image deletion (only replace via upload).
- Product export download (no export route).
- Product schema get/toggle (gateway does not route `/schema`).
- Category/unit update/delete (M2).
- Purchase-scope custom fields (M2).
- Subscription/shop deletion/printer ping (M2).

## 7. Planned file changes

- `lib/features/products/data/mappers/product_dto_mapper.dart` — flat product/variant/inventory parsing + new create/update payload builders.
- `lib/features/products/data/repositories/api_product_repository.dart` — new product/inventory/catalog/custom-field endpoints; 501 for unsupported.
- `lib/features/inventory/data/mappers/inventory_dto_mapper.dart` — new stock movement record parsing.
- `lib/features/inventory/data/repositories/api_inventory_repository.dart` — new movement list/detail + adjustment endpoints.
- `lib/core/constants/api_endpoints.dart` — only if a verified constant is missing.
- Tests: `test/features/products/*`, `test/features/inventory/*`, `test/phase5_inventory_products_suppliers_digital_store_test.dart`, `test/product_screen_test.dart` (if affected).

## 8. Verification plan

1. `flutter analyze` (whole project).
2. `flutter test test/features/products test/features/inventory test/stock_adjustment_screen_test.dart test/stock_calculator_test.dart`.
3. M2 regression: `flutter test test/features/settings test/features/digital_store`.
4. Full `flutter test`; expected remaining failures only the 3 tracked dashboard/analytics tests.
5. Live backend (gateway `:8080`) smoke: login, list products, create product, upload image, stock-in, stock adjustment, movement list/detail, custom field values; skip when infra is not running and record it as blocked, not passed.
