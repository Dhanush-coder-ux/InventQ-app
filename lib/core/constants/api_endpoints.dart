/// Verified API paths routed through the inventQ Unified Gateway (`/api/v1`).
/// All paths intentionally omit the `/api/v1` prefix because [ApiConfig]
/// supplies the gateway base URL (e.g. `http://127.0.0.1:8080/api/v1`).
class ApiEndpoints {
  ApiEndpoints._();

  // â”€â”€ Authentication (`inventq-authentication-service`) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static const String authSignup = '/auth/signup';
  static const String authSignin = '/auth/signin';
  static const String authOtpSend = '/auth/otp/send';
  static const String authForgotPassword = '/auth/forgot-password';
  static const String authResetPassword = '/auth/reset-password';
  static const String authChangePassword = '/auth/change-password';
  static const String authRefresh = '/auth/refresh';
  static const String authMe = '/auth/me';
  static String authPlatformConfig(String platform) =>
      '/auth/platforms/$platform/config';

  // â”€â”€ Shops (`inventq-shop-service`) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static const String shops = '/shops';
  static String shopsByUser(String userId) => '/shops/user/$userId';
  static const String shopsSuggest = '/shops/suggest';
  static const String shopsSearch = '/shops/search';
  static String shopById(String shopId) => '/shops/$shopId';
  static String shopWithDigital(String shopId) => '/shops/$shopId/with-digital';
  static String shopDigitalStore(String shopId) =>
      '/shops/$shopId/digital-store';
  static String shopImages(String shopId) => '/shops/$shopId/images';
  static String shopAnnouncements(String shopId) =>
      '/shops/$shopId/announcements';
  static String shopAnnouncementById(String shopId, String announcementId) =>
      '/shops/$shopId/announcements/$announcementId';
  static String shopAnnouncementImage(String shopId, String announcementId) =>
      '/shops/${Uri.encodeComponent(shopId)}/announcements/${Uri.encodeComponent(announcementId)}/image';
  static String shopReviews(String shopId) => '/shops/$shopId/reviews';
  static String shopReviewById(String shopId, String reviewId) =>
      '/shops/$shopId/reviews/$reviewId';
  static String shopFollowers(String shopId) => '/shops/$shopId/followers';
  static String shopFollow(String shopId) => '/shops/$shopId/follow';
  static String shopUnfollow(String shopId) => '/shops/$shopId/unfollow';

  // â”€â”€ Employees (`inventq-employee-service`) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static const String employees = '/employees';
  static const String employeeActivate = '/employees/activate';
  static String employeeResendActivation(String id) =>
      '/employees/${Uri.encodeComponent(id)}/resend-activation';
  static String employeesByShop(String shopId) => '/employees/shop/$shopId';
  static String employeeById(String employeeId) => '/employees/$employeeId';
  static const String employeesSuggest = '/employees/suggest';
  static const String employeesSearch = '/employees/search';

  // â”€â”€ Products (`inventq-product-service`) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static const String barcodeGenerate = '/sequences/barcode/generate';
  static const String products = '/products';
  static String productsByShop(String shopId) => '/products/shop/$shopId';
  static String productById(String productId) => '/products/$productId';
  static String productImages(String productId) =>
      '/products/$productId/images';
  static const String productsBulkImport = '/products/bulk-import';
  static const String productsSearch = '/products/search';
  static const String productsSuggest = '/products/suggest';
  static const String productsCheck = '/products/check';
  static const String productsActivate = '/products/activate';

  // â”€â”€ Inventory (`inventq-inventory-service`) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static const String inventory = '/inventory';
  static String inventoryByShop(String shopId) => '/inventory/shop/$shopId';
  static String inventoryById(String inventoryId) => '/inventory/$inventoryId';
  static String inventoryByProduct(String productId) =>
      '/inventory/product/$productId';
  static String inventoryImportStatus(String shopId) =>
      '/inventory/import-status/$shopId';
  static const String inventoryStockIn = '/inventory/stock-in';
  static const String inventoryStockOut = '/inventory/stock-out';
  static const String inventoryAdjust = '/inventory/adjust';
  static const String inventoryReserve = '/inventory/reserve';
  static const String inventoryImportComplete = '/inventory/import-complete';
  static const String inventoryDirectAdd = '/inventory/direct-add';
  static const String inventoryBulkImport = '/inventory/bulk-import';

  // â”€â”€ Stock Movements (`inventq-stock-movement-service`) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static const String stockMovements = '/stock-movements';
  static String stockMovementsByShop(String shopId) =>
      '/stock-movements/shop/$shopId';
  static String stockMovementById(String movementId) =>
      '/stock-movements/$movementId';
  static const String stockMovementsRecord = '/stock-movements/record';
  static const String stockMovementsAdjust = '/stock-movements/adjust';

  // â”€â”€ Customers (`inventq-customer-service`) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static const String customers = '/customers';
  static String customersByShop(String shopId) => '/customers/shop/$shopId';
  static String customerById(String customerId) => '/customers/$customerId';
  static const String customersSuggest = '/customers/suggest';
  static const String customersSearch = '/customers/search';

  // â”€â”€ Suppliers (`inventq-supplier-service`) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static const String suppliers = '/suppliers';
  static String suppliersByShop(String shopId) => '/suppliers/shop/$shopId';
  static String supplierById(String supplierId) => '/suppliers/$supplierId';
  static const String suppliersSuggest = '/suppliers/suggest';
  static const String suppliersSearch = '/suppliers/search';

  // â”€â”€ Purchases (`inventq-purchase-service`) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static const String purchases = '/purchases';
  static const String purchasesDraft = '/purchases/draft';
  static String purchasesByShop(String shopId) => '/purchases/shop/$shopId';
  static String purchasesProjectionByShop(String shopId) =>
      '/purchases/projection/shop/$shopId';
  static String purchaseById(String purchaseId) => '/purchases/$purchaseId';
  static String purchaseCancel(String purchaseId) =>
      '/purchases/$purchaseId/cancel';
  static String purchaseReturn(String purchaseId) =>
      '/purchases/$purchaseId/return';
  static String purchaseClearOutstanding(String purchaseId) =>
      '/purchases/$purchaseId/clear-outstanding';
  static const String purchasesOutstandingSummary =
      '/purchases/outstanding/summary';
  static String purchasePaymentsBySupplier(String supplierId) =>
      '/purchases/payments/supplier/$supplierId';

  // â”€â”€ Orders / POS / Returns (`inventq-order-service`) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static const String orders = '/orders';
  static String ordersByShop(String shopId) => '/orders/shop/$shopId';
  static String orderById(String orderId) => '/orders/$orderId';
  static const String orderCarts = '/orders/carts';
  static String orderCartById(String cartId) => '/orders/carts/$cartId';
  static String orderCartItems(String cartId) => '/orders/carts/$cartId/items';
  static String orderCartCheckout(String cartId) =>
      '/orders/carts/$cartId/checkout';
  static String orderClearOutstanding(String orderId) =>
      '/orders/$orderId/clear-outstanding';
  static String orderStatus(String orderId) => '/orders/$orderId/status';
  static String orderReturnExchangeRequest(String orderId) =>
      '/orders/$orderId/return-exchange-request';
  static String orderReturnRequestReject(String orderId) =>
      '/orders/$orderId/return-request/reject';
  static String orderReturn(String orderId) => '/orders/$orderId/return';
  static String orderExchange(String orderId) => '/orders/$orderId/exchange';
  static String orderReturnsExchanges(String orderId) =>
      '/orders/$orderId/returns-exchanges';
  static const String returnsExchanges = '/orders/returns-exchanges';
  static String returnsExchangesByShop(String shopId) =>
      '/orders/returns-exchanges/shop/$shopId';
  static String returnExchangeById(String recordId) =>
      '/orders/returns-exchanges/$recordId';
  static const String ordersOutstandingSummary = '/orders/outstanding/summary';
  static String orderPaymentsByCustomer(String customerId) =>
      '/orders/payments/customer/$customerId';

  // â”€â”€ Analytics (`inventq-analytics-service`) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static const String analyticsIngest = '/analytics/ingest';
  static const String analyticsSync = '/analytics/sync';
  static const String automationAnalyticsSync =
      '/automations/jobs/analytics-sync';
  static const String automationImport = '/automations/jobs/import';
  static const String analyticsDashboard = '/analytics/dashboard';
  static const String analyticsKpiCards = '/analytics/kpi-cards';
  static String analyticsService(String serviceName) =>
      '/analytics/services/$serviceName';

  // â”€â”€ Notifications (`inventq-notification-service`) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static const String notificationsSend = '/notifications/send';
  static String notificationsByShop(String shopId) =>
      '/notifications/shop/$shopId';
  static String notificationRead(String notificationId) =>
      '/notifications/$notificationId/read';
  static const String notificationsReadAll = '/notifications/read-all';
  static String notificationById(String notificationId) =>
      '/notifications/$notificationId';
  static const String notificationsClearAll = '/notifications/clear-all';
  static String notificationsWebSocket(String shopId) =>
      '/ws/notifications/$shopId';

  // â”€â”€ Utility (`inventq-utility-service`) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static const String catalogShopCategories = '/catalog/shop-categories';
  static const String catalogProductCategories = '/catalog/product-categories';
  static String catalogCustomCategories(String shopId) =>
      '/catalog/shops/$shopId/custom-categories';
  static const String catalogUnits = '/catalog/units';
  static String catalogSubUnits(String unitCode) =>
      '/catalog/units/$unitCode/sub-units';
  static const String validateShopCategories =
      '/catalog/validate-shop-categories';
  static const String validateProductCatalog =
      '/catalog/validate-product-catalog';

  static const String customFieldDefinitions = '/custom-fields/definitions';
  static String customFieldDefinitionsByShop(String shopId) =>
      '/custom-fields/definitions/shop/$shopId';
  static const String customFieldValues = '/custom-fields/values';
  static String customFieldValuesByEntity(String entityType, String entityId) =>
      '/custom-fields/values/$entityType/$entityId';

  static const String sequencePrefixes = '/sequences/prefixes';
  static String sequencePrefix(String serviceName) =>
      '/sequences/prefixes/$serviceName';
  static const String sequencesInitShop = '/sequences/init-shop';
  static const String sequencesNext = '/sequences/next';
  static const String sequencesAll = '/sequences/all';
  static String sequencesByShop(String shopId) => '/sequences/shop/$shopId';

  static const String activityLogs = '/activity-logs';
  static const String activityLogsSync = '/activity-logs/sync';
  static String activityLogsByShop(String shopId) =>
      '/activity-logs/shop/$shopId';
}
