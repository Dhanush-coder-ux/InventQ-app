import 'package:flutter/material.dart';

/// Employee roles matching `EmployeeRoleEnums` and `EmployeeForm.tsx` in React.
enum EmployeeRole {
  owner('OWNER', 'Owner', 'Full ownership including billing, staff, and shop settings'),
  superAdmin('SUPER_ADMIN', 'Super Admin', 'Full administrative control across all store modules'),
  admin('ADMIN', 'Admin', 'Operations manager with purchases, stock, staff, and Billing access'),
  biller('BILLER', 'Biller', 'Point-of-Sale operator for billing, sales, customers, and orders'),
  user('USER', 'User', 'Basic store operator access for daily sales');

  final String apiValue;
  final String label;
  final String description;

  const EmployeeRole(this.apiValue, this.label, this.description);

  /// Roles selectable when creating or editing staff in `EmployeeForm.tsx`.
  static List<EmployeeRole> get selectableRoles => const [
        EmployeeRole.superAdmin,
        EmployeeRole.admin,
        EmployeeRole.biller,
      ];

  bool get isProtectedAdmin => this == EmployeeRole.owner || this == EmployeeRole.superAdmin;

  static EmployeeRole fromApiValue(String? raw) {
    final normalized = (raw ?? '').trim().toUpperCase().replaceAll('-', '_').replaceAll(' ', '_');
    if (normalized == 'STORE_OWNER' || normalized == 'SHOP_OWNER' || normalized == 'MERCHANT') {
      return EmployeeRole.owner;
    }
    for (final role in EmployeeRole.values) {
      if (role.apiValue == normalized || role.name.toUpperCase() == normalized) {
        return role;
      }
    }
    return EmployeeRole.biller;
  }
}

/// Optional employee department matching `EmployeeDepartmentEnums`.
enum EmployeeDepartment {
  sales('SALES', 'Sales'),
  biller('BILLER', 'Biller'),
  manager('MANAGER', 'Manager');

  final String apiValue;
  final String label;

  const EmployeeDepartment(this.apiValue, this.label);

  static EmployeeDepartment? fromApiValue(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final normalized = raw.trim().toUpperCase();
    for (final dept in EmployeeDepartment.values) {
      if (dept.apiValue == normalized) return dept;
    }
    return null;
  }
}

/// Application module keys matching `MODULE_MAP` in `market-place/src/components/layouts/Sidebar.tsx`.
enum AppModuleKey {
  dashboard('DASHBOARD', 'Dashboard', '/', Icons.dashboard_outlined, 'KPI overview and daily summary'),
  products('PRODUCTS', 'Products', '/products', Icons.inventory_2_outlined, 'Catalog, variants, and pricing'),
  suppliers('SUPPLIERS', 'Suppliers', '/suppliers', Icons.local_shipping_outlined, 'Vendor directory and payables ledger'),
  purchases('PURCHASES', 'Purchases', '/purchases', Icons.shopping_bag_outlined, 'Purchase entries and returns'),
  inventory('INVENTORY', 'Live Stock', '/inventory', Icons.warehouse_outlined, 'Real-time stock and adjustments'),
  billing('BILLING', 'Billing', '/billing', Icons.point_of_sale_rounded, 'Billing terminal and quick checkout'),
  sales('SALES', 'Sales & Invoices', '/sales', Icons.receipt_long_outlined, 'Invoices, payments, and returns'),
  customers('CUSTOMERS', 'Customers', '/customers', Icons.people_outline_rounded, 'Customer accounts and khata ledger'),
  employees('EMPLOYEES', 'Staff & Roles', '/employees', Icons.badge_outlined, 'Team directory and role permissions'),
  digitalStore('DIGITAL_STORE', 'Digital Store', '/digital-store', Icons.storefront_outlined, 'Online storefront configuration'),
  onlineOrders('ONLINE_ORDERS', 'Online Orders', '/orders', Icons.shopping_cart_outlined, 'Fulfillment, packing, and delivery');

  final String apiKey;
  final String label;
  final String routePath;
  final IconData icon;
  final String description;

  const AppModuleKey(
    this.apiKey,
    this.label,
    this.routePath,
    this.icon,
    this.description,
  );
}

/// Role-to-module matrix aligned with `/employees/modules/allowed` and `MODULE_MAP`.
class RolePermissionMatrix {
  final Map<EmployeeRole, Set<AppModuleKey>> _roleModules;

  RolePermissionMatrix(Map<EmployeeRole, Set<AppModuleKey>> roleModules)
      : _roleModules = {
          for (final entry in roleModules.entries) entry.key: Set<AppModuleKey>.from(entry.value),
        };

  factory RolePermissionMatrix.defaults() {
    final allModules = AppModuleKey.values.toSet();
    final billerModules = {
      AppModuleKey.dashboard,
      AppModuleKey.billing,
      AppModuleKey.sales,
      AppModuleKey.customers,
      AppModuleKey.onlineOrders,
      AppModuleKey.products,
      AppModuleKey.inventory,
    };
    final userModules = {
      AppModuleKey.dashboard,
      AppModuleKey.billing,
      AppModuleKey.sales,
      AppModuleKey.customers,
    };

    return RolePermissionMatrix({
      EmployeeRole.owner: allModules,
      EmployeeRole.superAdmin: allModules,
      EmployeeRole.admin: allModules,
      EmployeeRole.biller: billerModules,
      EmployeeRole.user: userModules,
    });
  }

  Set<AppModuleKey> allowedModulesFor(EmployeeRole role) {
    return Set<AppModuleKey>.unmodifiable(_roleModules[role] ?? const <AppModuleKey>{});
  }

  /// Modules where [role] may perform write mutations (create/update/delete).
  /// Read-only modules permit viewing/listing while blocking write operations.
  bool canWriteModule(EmployeeRole role, AppModuleKey module) {
    if (!allowedModulesFor(role).contains(module)) return false;
    switch (role) {
      case EmployeeRole.owner:
      case EmployeeRole.superAdmin:
      case EmployeeRole.admin:
        return true;
      case EmployeeRole.biller:
        return module == AppModuleKey.billing ||
            module == AppModuleKey.customers ||
            module == AppModuleKey.onlineOrders;
      case EmployeeRole.user:
        return false;
    }
  }

  bool isRoleEditable(EmployeeRole role) {
    return role == EmployeeRole.admin || role == EmployeeRole.biller || role == EmployeeRole.user;
  }

  RolePermissionMatrix withUpdatedRole(EmployeeRole role, Set<AppModuleKey> modules) {
    final next = {
      for (final entry in _roleModules.entries) entry.key: Set<AppModuleKey>.from(entry.value),
    };
    // Dashboard stays enabled so a user can always land on home safely.
    next[role] = {...modules, AppModuleKey.dashboard};
    return RolePermissionMatrix(next);
  }
}
