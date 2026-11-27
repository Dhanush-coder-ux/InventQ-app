/// Verified API paths routed through `Hyperlocal-Gateway` (`/api/{service}`).
/// All paths intentionally omit the leading `/api` prefix because [ApiConfig]
/// supplies the gateway base URL (e.g. `http://10.0.2.2:8000/api`).
class ApiEndpoints {
  ApiEndpoints._();

  // Authentication
  static const String authBase = '/auth';
  static const String authLogin = '/auth/login';
  static const String authSignup = '/auth/signup';
  static const String authLoginUrl = '/auth/login-url';
  static const String authSignupUrl = '/auth/signup-url';
  static const String authCallback = '/auth/callback';
  static const String authPollStatus = '/auth/poll-status';
  static const String authVerify = '/auth/verify';
  static const String authSigninVerify = '/auth/signin/verify';
  static const String authSignupVerify = '/auth/signup/verify';
  static const String authRefresh = '/auth/refresh';
  static const String authRevoke = '/auth/revoke';
  static const String authForgotPassword = '/auth/forgot-password';
  static const String authResetPassword = '/auth/reset-password';
  static const String authChangePassword = '/auth/change-password';

  // Shops & Subscriptions (Hyperlocal-ShopEmp-Service)
  static const String shops = '/shops';
  static String shopsByUser(String userId) => '/shops/by/user/$userId';
  static String shopById(String shopId) => '/shops/by/$shopId';
  static const String shopsUploadImages = '/shops/upload/images';
  static String shopFollowers(String shopId) => '/shops/followers/shop/$shopId';
  static String shopRequestDeletion(String shopId) =>
      '/shops/$shopId/request-deletion';
  static String shopConfirmDeletion(String shopId) =>
      '/shops/$shopId/confirm-deletion';
  static const String subscriptions = '/shops/subscriptions';

  // Employees & RBAC (Hyperlocal-ShopEmp-Service)
  static const String employees = '/employees';
  static const String allowedModules = '/employees/modules/allowed';

  // Products & Inventory (Hyperlocal-Inventory-Service)
  static const String inventories = '/inventories';
  static const String inventoryCustomFields = '/inventories/custom-fields';
  static const String inventoryExport = '/inventories/export';

  // Stock Movements & Adjustments (Hyperlocal-StockAdjMov-Service)
  static const String stockMovAdj = '/stockmovadj';
  static const String stockMovAdjCart = '/stockmovadj/cart';

  // Customers & Suppliers
  static const String customers = '/customers';
  static const String customerCustomFields = '/customers/custom-fields';
  static const String suppliers = '/suppliers';
  static const String supplierCustomFields = '/suppliers/custom-fields';

  // Purchases & Purchase Custom Fields (verified against Gateway constants)
  static const String purchases = '/purchases';
  static const String purchaseCustomFields = '/purchase-fields';
  static const String purchaseReturns = '/purchases/returns';

  // Orders, POS Cart, Returns & Exchanges (Hyperlocal-Order-Service)
  static const String orders = '/orders';
  static const String orderCart = '/cart';
  static const String returns = '/returns';
  static const String exchanges = '/exchanges';

  // Analytics, Notifications, Digital Store & Utilities
  static const String analytics = '/analytics';
  static const String analyticsDashboard = '/analytics-dashboard';
  static const String notifications = '/notifications';
  static const String digitalStore = '/digitalstore';
  static const String utilities = '/utilities';
  static const String uploadAssets = '/utilities/upload/assets';
  static const String shopCategories = '/utilities/shop-categories';
  static const String predefinedShopCategories =
      '/utilities/shop-categories/predefined';
  static String shopCategoriesSync(String shopId) =>
      '/utilities/shop-categories/$shopId';
  static const String shopUnits = '/utilities/shop-units';
  static const String shopUiIds = '/utilities/shop-ui-ids';
  static const String shopIdConfig = '/utilities/shop-id-config';
  static const String activityLogs = '/utilities/activity-logs';
  static const String printer = '/printer';
  static const String printerNetworkPing = '/printer/network-ping';
  static const String printerNetworkPrint = '/printer/network-print';
}
