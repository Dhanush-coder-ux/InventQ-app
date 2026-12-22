# InventQ Flutter global toast implementation

`ToastService` is the application-wide entry point for success, error, warning, and info messages. Callers can supply a custom duration, omit the close button, or attach a recovery action. Defaults are three seconds for success, warning, and info and four seconds for errors.

`InventQApp` mounts one `AppToastHost` above the router. The host renders an independent overlay and does not change page layout. Three notices can appear at once, with further notices queued. The overlay respects safe-area insets on phones, aligns top-right on wider windows, adapts its colors to the current theme, and honors reduced motion. Navigation clears old notices and the host detaches on disposal. Each toast owns its animation and timer.

## Files created

- [Toast types](lib/core/notifications/toast_type.dart)
- [Toast service](lib/core/notifications/toast_service.dart)
- [Overlay host and route observer](lib/core/notifications/app_toast.dart)
- [Print feedback adapter](lib/features/billing/presentation/widgets/print_feedback.dart)
- [Overlay widget tests](test/core/notifications/app_toast_test.dart)

## Application wiring

- [App root](lib/app.dart)
- [Router](lib/core/router/app_router.dart)

## Migrated feedback

The audit found 164 legacy SnackBar calls. Source checks found no remaining SnackBar, ScaffoldMessenger, MaterialBanner, or Fluttertoast call sites in `lib`.

| Area | Toast feedback |
| --- | --- |
| Authentication | Sign-in failures and network errors, OTP and store creation results, and support actions |
| Products and inventory | Create, edit, import, export, copy, stock adjustment, and validation warnings |
| Customers and suppliers | Directory actions, create and edit, outstanding-balance guardrails, payment results, and Billing customer attachment |
| Billing, Sales, and Orders | Cart and checkout failures, print and share results, return and exchange feedback, and status changes |
| Purchases and stock receipts | Save and draft results, purchase actions, returns, and form-level failures |
| Storefront, Staff, Settings, and Inbox | Publishing, storefront preferences, invitations and permissions, settings and subscription results, and inbox actions |

### Shared widgets

- [`excel_import_sheet.dart`](lib/core/widgets/excel_import_sheet.dart)

### Authentication and store creation

- [`create_shop_screen.dart`](lib/features/auth/presentation/screens/create_shop_screen.dart)
- [`login_screen.dart`](lib/features/auth/presentation/screens/login_screen.dart)

### Billing and printing

- [`document_field_resolver.dart`](lib/features/billing/data/services/document_field_resolver.dart)
- [`invoice_preview_screen.dart`](lib/features/billing/presentation/screens/invoice_preview_screen.dart)
- [`pos_screen.dart`](lib/features/billing/presentation/screens/pos_screen.dart)
- [`receipt_preview_screen.dart`](lib/features/billing/presentation/screens/receipt_preview_screen.dart)
- [`attach_customer_sheet.dart`](lib/features/billing/presentation/widgets/attach_customer_sheet.dart)
- [`pos_cart_tab.dart`](lib/features/billing/presentation/widgets/pos_cart_tab.dart)
- [`pos_payment_tab.dart`](lib/features/billing/presentation/widgets/pos_payment_tab.dart)
- [`print_feedback.dart`](lib/features/billing/presentation/widgets/print_feedback.dart)

### Customers

- [`customer_balance_summary_screen.dart`](lib/features/customers/presentation/screens/customer_balance_summary_screen.dart)
- [`customer_detail_screen.dart`](lib/features/customers/presentation/screens/customer_detail_screen.dart)
- [`customer_form_screen.dart`](lib/features/customers/presentation/screens/customer_form_screen.dart)
- [`customers_screen.dart`](lib/features/customers/presentation/screens/customers_screen.dart)
- [`collect_payment_sheet.dart`](lib/features/customers/presentation/widgets/collect_payment_sheet.dart)

### Dashboard

- [`dashboard_screen.dart`](lib/features/dashboard/presentation/screens/dashboard_screen.dart)
- [`dashboard_header.dart`](lib/features/dashboard/presentation/widgets/dashboard_header.dart)

### Digital storefront

- [`delivery_preferences_screen.dart`](lib/features/digital_store/presentation/screens/delivery_preferences_screen.dart)
- [`digital_store_screen.dart`](lib/features/digital_store/presentation/screens/digital_store_screen.dart)
- [`operating_hours_screen.dart`](lib/features/digital_store/presentation/screens/operating_hours_screen.dart)
- [`setup_digital_store_screen.dart`](lib/features/digital_store/presentation/screens/setup_digital_store_screen.dart)
- [`store_announcements_tab.dart`](lib/features/digital_store/presentation/widgets/store_announcements_tab.dart)
- [`store_products_tab.dart`](lib/features/digital_store/presentation/widgets/store_products_tab.dart)
- [`store_settings_tab.dart`](lib/features/digital_store/presentation/widgets/store_settings_tab.dart)

### Staff and roles

- [`employee_detail_screen.dart`](lib/features/employees/presentation/screens/employee_detail_screen.dart)
- [`employee_form_screen.dart`](lib/features/employees/presentation/screens/employee_form_screen.dart)
- [`employees_screen.dart`](lib/features/employees/presentation/screens/employees_screen.dart)
- [`role_permissions_tab.dart`](lib/features/employees/presentation/widgets/role_permissions_tab.dart)

### Inventory

- [`inventory_screen.dart`](lib/features/inventory/presentation/screens/inventory_screen.dart)
- [`stock_adjustment_screen.dart`](lib/features/inventory/presentation/screens/stock_adjustment_screen.dart)
- [`stock_card.dart`](lib/features/inventory/presentation/widgets/stock_card.dart)

### Notification inbox

- [`notifications_screen.dart`](lib/features/notifications/presentation/screens/notifications_screen.dart)

### Orders and return requests

- [`order_detail_screen.dart`](lib/features/orders/presentation/screens/order_detail_screen.dart)
- [`accept_order_serial_sheet.dart`](lib/features/orders/presentation/widgets/accept_order_serial_sheet.dart)
- [`create_return_request_sheet.dart`](lib/features/orders/presentation/widgets/create_return_request_sheet.dart)
- [`order_status_ui.dart`](lib/features/orders/presentation/widgets/order_status_ui.dart)
- [`return_request_card.dart`](lib/features/orders/presentation/widgets/return_request_card.dart)

### Products

- [`product_detail_screen.dart`](lib/features/products/presentation/screens/product_detail_screen.dart)
- [`product_form_screen.dart`](lib/features/products/presentation/screens/product_form_screen.dart)
- [`products_screen.dart`](lib/features/products/presentation/screens/products_screen.dart)
- [`product_export_sheet.dart`](lib/features/products/presentation/widgets/product_export_sheet.dart)

### Purchases

- [`production_form_screen.dart`](lib/features/purchases/presentation/screens/production_form_screen.dart)
- [`purchase_form_screen.dart`](lib/features/purchases/presentation/screens/purchase_form_screen.dart)
- [`purchase_order_form_screen.dart`](lib/features/purchases/presentation/screens/purchase_order_form_screen.dart)
- [`purchases_screen.dart`](lib/features/purchases/presentation/screens/purchases_screen.dart)
- [`receive_goods_screen.dart`](lib/features/purchases/presentation/screens/receive_goods_screen.dart)
- [`purchase_item_picker_sheet.dart`](lib/features/purchases/presentation/widgets/purchase_item_picker_sheet.dart)
- [`purchase_return_sheet.dart`](lib/features/purchases/presentation/widgets/purchase_return_sheet.dart)

### Sales

- [`return_order_screen.dart`](lib/features/sales/presentation/screens/return_order_screen.dart)
- [`sales_export_sheet.dart`](lib/features/sales/presentation/widgets/sales_export_sheet.dart)

### Settings

- [`bill_receipt_settings_screen.dart`](lib/features/settings/presentation/screens/bill_receipt_settings_screen.dart)
- [`custom_fields_settings_screen.dart`](lib/features/settings/presentation/screens/custom_fields_settings_screen.dart)
- [`dropdown_settings_screen.dart`](lib/features/settings/presentation/screens/dropdown_settings_screen.dart)
- [`gst_business_settings_screen.dart`](lib/features/settings/presentation/screens/gst_business_settings_screen.dart)
- [`invoice_template_settings_screen.dart`](lib/features/settings/presentation/screens/invoice_template_settings_screen.dart)
- [`legal_document_screen.dart`](lib/features/settings/presentation/screens/legal_document_screen.dart)
- [`receipt_printer_settings_screen.dart`](lib/features/settings/presentation/screens/receipt_printer_settings_screen.dart)
- [`shop_profile_screen.dart`](lib/features/settings/presentation/screens/shop_profile_screen.dart)
- [`subscription_plans_screen.dart`](lib/features/settings/presentation/screens/subscription_plans_screen.dart)

### Suppliers

- [`supplier_detail_screen.dart`](lib/features/suppliers/presentation/screens/supplier_detail_screen.dart)
- [`supplier_form_screen.dart`](lib/features/suppliers/presentation/screens/supplier_form_screen.dart)
- [`suppliers_screen.dart`](lib/features/suppliers/presentation/screens/suppliers_screen.dart)
- [`supplier_record_payment_sheet.dart`](lib/features/suppliers/presentation/widgets/supplier_record_payment_sheet.dart)

## Validation and remaining scope

- `flutter analyze --no-pub` passed. Targeted analysis of the final stock-adjustment and product smoke paths also passed.
- `flutter test --no-pub` passed 428 tests with four opt-in tests skipped. [Regression log](build/toast-full-final.log)
- Four opted-in M6, M8, and M9 tests passed against the local Gateway with disposable data. Their coverage includes checkout and return, product creation and update through the backend, stock adjustment, rejected sign-in, and the customer creation and Billing attachment toasts. [Live log](build/toast-live-final.log)
- A follow-up live UI run saved a product edit and verified that the Product updated toast appeared after the form returned to Product Detail. [Product edit log](build/toast-live-product.log)
- The overlay widget tests cover the four default durations, stacking and queueing, mobile safe areas, desktop placement, light and dark themes, long messages, manual and automatic dismissal, route changes, disposal, and the System PDF action callback.
- The Login widget test checks a simulated network failure. The Product Detail widget test checks a failed custom-field write. Purchase form tests verify that validation still blocks submission and displays feedback.

Updated verification fixtures are in [live Billing](test/m6_live_gateway_test.dart), [live Flutter UI](test/m9_live_ui_test.dart), [authentication](test/features/auth/api_auth_repository_test.dart), [products](test/features/products/products_screen_test.dart), [purchases](test/features/purchases/purchase_phase1_regression_test.dart), [inventory](test/inventory_screen_test.dart), [subscription](test/phase3_parity_regression_test.dart), and [customer balance summary](test/phase6_secondary_pages_exports_bulk_ops_test.dart). The Purchase Returns KPI card kept its new title and the existing Returns filter chip label was restored.

Field validation, OTP and payment-amount correction messages, data-load and retry states, loading indicators, destructive confirmations, and transaction summaries with next actions remain embedded in their original views. The app's existing theme configuration remains in use. Dark rendering is covered by the host's widget tests.

Physical printer transport and a manual pass through every migrated screen remain unverified. The print fallback action has widget coverage. The availability of the Gateway and existing authorization rules still govern each workflow.
