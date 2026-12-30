import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_response_parser.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/core/utils/pricing_calculator.dart';
import 'package:mobile_app/features/auth/data/models/shop_model.dart';
import 'package:mobile_app/features/auth/data/models/user_model.dart';
import 'package:mobile_app/features/auth/data/repositories/auth_repository.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:mobile_app/features/employees/data/repositories/api_employee_repository.dart';
import 'package:mobile_app/features/billing/data/models/customer_model.dart'
    as billing;
import 'package:mobile_app/features/billing/data/models/payment_split_model.dart';
import 'package:mobile_app/features/billing/data/repositories/api_billing_repository.dart';
import 'package:mobile_app/features/customers/data/models/customer_ledger_model.dart';
import 'package:mobile_app/features/customers/data/models/customer_model.dart';
import 'package:mobile_app/features/customers/data/repositories/api_customer_repository.dart';
import 'package:mobile_app/features/customers/data/utils/customer_outstanding_calculator.dart';
import 'package:mobile_app/features/dashboard/data/models/dashboard_models.dart';
import 'package:mobile_app/features/dashboard/data/repositories/api_dashboard_repository.dart';
import 'package:mobile_app/features/dashboard/presentation/widgets/dashboard_header.dart';
import 'package:mobile_app/features/dashboard/presentation/widgets/kpi_cards_section.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';
import 'package:mobile_app/features/products/data/repositories/api_product_repository.dart';
import 'package:mobile_app/features/products/presentation/widgets/product_card.dart';
import 'package:mobile_app/features/purchases/data/models/purchase_model.dart';
import 'package:mobile_app/features/purchases/data/repositories/api_purchase_repository.dart';
import 'package:mobile_app/features/purchases/data/repositories/purchase_repository.dart';
import 'package:mobile_app/features/purchases/presentation/screens/purchase_detail_screen.dart';
import 'package:mobile_app/features/purchases/utils/purchase_calculator.dart';
import 'package:mobile_app/features/sales/data/repositories/api_sales_repository.dart';
import 'package:mobile_app/features/settings/data/repositories/api_settings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LiveHttpOverrides extends HttpOverrides {}

const Set<String> _redactedKeys = {
  'authorization',
  'access_token',
  'refresh_token',
  'token',
  'password',
  'otp',
  'dev_otp',
  'cookie',
  'set-cookie',
  'email',
  'phone',
  'mobile_number',
  'address',
  'gst_number',
  'gstin',
};

final RegExp _uuidRe = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);

dynamic _sanitize(dynamic value, {String? key}) {
  if (key != null && _redactedKeys.contains(key.toLowerCase())) {
    return '[REDACTED]';
  }
  if (value is Map) {
    final out = <String, dynamic>{};
    value.forEach((k, v) {
      out[k.toString()] = _sanitize(v, key: k.toString());
    });
    return out;
  }
  if (value is List) {
    return value.map((e) => _sanitize(e)).toList();
  }
  if (value is String && value.startsWith('Bearer ')) {
    return 'Bearer [REDACTED]';
  }
  return value;
}

class _SanitizedEvidenceInterceptor extends Interceptor {
  final List<Map<String, dynamic>> records = [];
  String currentScenario = 'bootstrap';

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    records.add({
      'scenario': currentScenario,
      'method': response.requestOptions.method,
      'path': response.requestOptions.path,
      'query': _sanitize(response.requestOptions.queryParameters),
      'status': response.statusCode,
      'request': _sanitize(response.requestOptions.data),
      'response': _sanitize(response.data),
    });
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    records.add({
      'scenario': currentScenario,
      'method': err.requestOptions.method,
      'path': err.requestOptions.path,
      'query': _sanitize(err.requestOptions.queryParameters),
      'status': err.response?.statusCode ?? err.type.name,
      'request': _sanitize(err.requestOptions.data),
      'response': _sanitize(err.response?.data ?? err.message),
    });
    handler.next(err);
  }
}

void main() => registerLiveReg20261228();

void registerLiveReg20261228({bool onDevice = false}) {
  testWidgets(
    'LIVE-REG-20261228 end-to-end local gateway regression (Scenarios 1-6)',
    (tester) async {
      final fontFetching = GoogleFonts.config.allowRuntimeFetching;
      GoogleFonts.config.allowRuntimeFetching = false;
      addTearDown(() => GoogleFonts.config.allowRuntimeFetching = fontFetching);
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(430, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final evidence = _SanitizedEvidenceInterceptor();
      final results = <String, dynamic>{};

      final dio = Dio(
        BaseOptions(
          baseUrl: 'http://127.0.0.1:8080/api/v1',
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
        ),
      )
        ..interceptors.addAll([evidence, ErrorInterceptor()])
        ..httpClientAdapter = IOHttpClientAdapter(
          createHttpClient: () => _LiveHttpOverrides().createHttpClient(null),
        );
      addTearDown(() => dio.close(force: true));

      final api = ApiClient(dio);
      final stamp = DateTime.now().millisecondsSinceEpoch.toString();
      final tag = 'LIVE-REG-20261228-$stamp';

      // Execute all live HTTP work inside runAsync
      final live = await tester.runAsync(() async {
        // ── Bootstrap isolated disposable user & GST-registered test shop ──
        evidence.currentScenario = 'bootstrap';
        final health = await api.get('/health');
        final email = 'livereg-$stamp@example.invalid';
        final authCfg = ApiResponseParser.extractMap(
          await api.get('/auth/platforms/inventq/config'),
        );
        String? otp;
        if (authCfg?['require_signup_otp'] == true) {
          final otpResp = ApiResponseParser.extractMap(
            await api.post('/auth/otp/send', data: {
              'platform': 'inventq',
              'email': email,
              'purpose': 'SIGNUP',
            }),
          );
          otp = otpResp?['dev_otp']?.toString();
        }
        final signup = ApiResponseParser.extractMap(
          await api.post('/auth/signup', data: {
            'platform': 'inventq',
            'email': email,
            'otp': ?otp,
            'password': 'RegPass!$stamp',
            'full_name': 'Reg Tester',
          }),
        )!;
        final token = signup['access_token'] as String;
        final userId = (signup['user'] as Map)['id'] as String;
        dio.options.headers['Authorization'] = 'Bearer $token';

        final shop = ApiResponseParser.extractMap(
          await api.post('/shops', data: {
            'name': 'Shop $tag',
            'user_id': userId,
            'city': 'Bengaluru',
            'categories': ['grocery'],
            'is_gst_registered': true,
            'gst_number': '29ABCDE1234F1Z5',
            'has_digital_store': true,
            'digital_store': {
              'store_slug': 'livereg-$stamp',
              'store_name': 'Shop $tag',
            },
          }),
        )!;
        final shopId = shop['id'] as String;
        await api.post('/sequences/init-shop', data: {'shop_id': shopId});

        final productRepo = ApiProductRepository(
          apiClient: api,
          shopIdGetter: () => shopId,
        );
        final purchaseRepo = ApiPurchaseRepository(
          apiClient: api,
          shopIdGetter: () => shopId,
        );
        final employeeRepo = ApiEmployeeRepository(
          apiClient: api,
          shopIdGetter: () => shopId,
        );
        final customerRepo = ApiCustomerRepository(
          apiClient: api,
          shopIdGetter: () => shopId,
        );
        final billingRepo = ApiBillingRepository(
          apiClient: api,
          productRepository: productRepo,
          customerRepository: customerRepo,
          shopIdGetter: () => shopId,
        );
        final salesRepo = ApiSalesRepository(
          apiClient: api,
          shopIdGetter: () => shopId,
        );
        final dashboardRepo = ApiDashboardRepository(
          apiClient: api,
          gstRegisteredGetter: () => true,
        );
        final settingsRepo = ApiSettingsRepository(
          apiClient: api,
          employeeRepository: employeeRepo,
          productRepository: productRepo,
          shopIdGetter: () => shopId,
        );

        // ── SCENARIO 1: Product, GST 18%, SKU, Barcode, Variant & Reopen ──
        evidence.currentScenario = 'S1_product_gst';
        final bcRes = ApiResponseParser.extractMap(
          await api.post('/sequences/barcode/generate', data: {
            'shop_id': shopId,
            'count': 1,
          }),
        );
        final generatedBarcode = (bcRes?['barcode'] ?? '').toString();
        final variantBarcode = ApiResponseParser.extractMap(
          await api.post('/sequences/barcode/generate', data: {
            'shop_id': shopId,
            'count': 1,
          }),
        )?['barcode']
            ?.toString();

        final variantProductInput = ProductModel(
          id: '',
          name: 'InventQ Test $tag Coffee',
          brand: 'InventQ Test',
          categoryId: 'grocery',
          categoryName: 'Grocery',
          unitId: 'pcs',
          unitName: 'pcs',
          barcode: generatedBarcode,
          sku: 'LR-COF-$stamp',
          mrp: 250.0,
          sellingPrice: 200.0,
          costPrice: 118.0,
          buyPriceTaxInclusive: true,
          gstRate: 18.0,
          trackStock: true,
          hasVariants: true,
          variants: [
            ProductVariantModel(
              id: 'var-gen-1',
              sku: 'LR-COF-250G',
              barcode: variantBarcode,
              attributes: const {'Pack': '250g'},
              sellingPrice: 200.0,
              costPrice: 118.0,
              mrp: 250.0,
              stock: 0,
              reorderPoint: 1,
              visibleOnline: false,
            ),
          ],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        final createdVarProduct =
            await productRepo.createProduct(variantProductInput);
        final reopenedVarProduct =
            await productRepo.getProductById(createdVarProduct.id);

        final simpleProductInput = ProductModel(
          id: '',
          name: 'InventQ Test $tag Sugar',
          brand: 'InventQ Test',
          categoryId: 'grocery',
          categoryName: 'Grocery',
          unitId: 'pcs',
          unitName: 'pcs',
          barcode: '',
          sku: 'LR-SUG-$stamp',
          mrp: 140.0,
          sellingPrice: 120.0,
          costPrice: 100.0,
          buyPriceTaxInclusive: true,
          gstRate: 18.0,
          trackStock: true,
          visibleOnline: false,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        final createdSimpleProduct =
            await productRepo.createProduct(simpleProductInput);

        final varId = reopenedVarProduct!.variants.first.id;
        results['S1'] = {
          'shop_id': shopId,
          'product_id': createdVarProduct.id,
          'variant_id': varId,
          'generated_barcode': generatedBarcode,
          'variant_barcode': variantBarcode,
          'reopened_name': reopenedVarProduct.name,
          'reopened_brand': reopenedVarProduct.brand,
          'reopened_gst': reopenedVarProduct.gstRate,
          'reopened_mrp': reopenedVarProduct.mrp,
          'reopened_barcode': reopenedVarProduct.barcode,
          'reopened_variant_name': reopenedVarProduct.variants.first.displayName,
          'reopened_variant_sku': reopenedVarProduct.variants.first.sku,
          'reopened_variant_barcode': reopenedVarProduct.variants.first.barcode,
          'reopened_variant_online':
              reopenedVarProduct.variants.first.visibleOnline,
        };

        // ── SCENARIO 2: Purchase, Charges, Landed Cost & Edit ──
        evidence.currentScenario = 'S2_purchase';
        final supplierRaw = ApiResponseParser.extractMap(
          await api.post('/suppliers', data: {
            'shop_id': shopId,
            'name': 'Roasters $tag',
            'city': 'Bengaluru',
            'category': 'wholesale',
            'phone': '987654${stamp.substring(stamp.length - 4)}',
          }),
        )!;
        final supplierId = supplierRaw['id'] as String;

        final poItems = [
          PurchaseItemModel(
            id: 'tmp-1',
            productId: createdVarProduct.id,
            variantId: varId,
            name: reopenedVarProduct.name,
            variantName: reopenedVarProduct.variants.first.displayName,
            sku: reopenedVarProduct.variants.first.sku,
            quantity: 2,
            buyPrice: 118.0, // INCLUSIVE 18%: taxable 100, gst 18 each
            sellingPrice: 200.0,
            mrp: 250.0,
            gstRate: 18.0,
          ),
          PurchaseItemModel(
            id: 'tmp-2',
            productId: createdSimpleProduct.id,
            name: createdSimpleProduct.name,
            sku: createdSimpleProduct.sku,
            quantity: 5,
            buyPrice: 100.0, // INCLUSIVE 18%: taxable 84.75, gst 15.25 each
            sellingPrice: 120.0,
            mrp: 140.0,
            gstRate: 18.0,
          ),
        ];
        final poSummary = PurchaseCalculator.calculateSummary(
          items: poItems,
          transportCharge: 50.0,
          otherCharge: 25.0,
          allocationMethod: ChargeAllocationMethod.byValue,
          gstMode: GstPricingMode.inclusive,
          isGstRegistered: true,
        );
        final createdPo = await purchaseRepo.createDirectPurchase(
          PurchaseModel(
            id: '',
            uiId: '',
            supplierId: supplierId,
            supplierName: 'Roasters $tag',
            invoiceNo: 'INV-$stamp',
            purchaseDate: DateTime.now(),
            gstMode: GstPricingMode.inclusive,
            isGstRegistered: true,
            chargeAllocationMethod: ChargeAllocationMethod.byValue,
            transportCharge: 50.0,
            otherCharge: 25.0,
            subtotal: poSummary.subtotal,
            totalGst: poSummary.totalGst,
            grandTotal: poSummary.grandTotal,
            paidAmount: 0.0,
            paymentMethod: PurchasePaymentMethod.none,
            items: poItems,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        );
        final reopenedPo = await purchaseRepo.getPurchaseById(createdPo.id);
        final poList = await purchaseRepo.getPurchases();

        // Update purchase (verify MRP/SP & buy_price do not double-multiply GST)
        final updatedPo = await purchaseRepo.updateDirectPurchase(
          reopenedPo!.copyWith(
            notes: 'Edited $tag',
            items: reopenedPo.items,
          ),
        );
        final afterEditPo = await purchaseRepo.getPurchaseById(updatedPo.id);

        results['S2'] = {
          'purchase_id': createdPo.id,
          'ui_id': reopenedPo.uiId,
          'expected_subtotal': poSummary.subtotal,
          'expected_gst': poSummary.totalGst,
          'expected_grand_total': poSummary.grandTotal,
          'expected_row0_landed': poSummary.rows[0].landedCostPerUnit,
          'expected_row1_landed': poSummary.rows[1].landedCostPerUnit,
          'actual_subtotal': reopenedPo.subtotal,
          'actual_gst': reopenedPo.totalGst,
          'actual_grand_total': reopenedPo.grandTotal,
          'actual_transport': reopenedPo.transportCharge,
          'actual_other': reopenedPo.otherCharge,
          'actual_supplier_name': reopenedPo.supplierName,
          'actual_supplier_is_uuid': _uuidRe.hasMatch(reopenedPo.supplierName),
          'actual_item0_variant': reopenedPo.items[0].variantName,
          'actual_item0_buy_price': reopenedPo.items[0].buyPrice,
          'actual_item0_mrp': reopenedPo.items[0].mrp,
          'actual_item0_sell_price': reopenedPo.items[0].sellingPrice,
          'actual_item0_gst': reopenedPo.items[0].gstRate,
          'actual_item0_landed': reopenedPo.items[0].landedCostPerUnit,
          'after_edit_grand_total': afterEditPo!.grandTotal,
          'after_edit_item0_buy_price': afterEditPo.items[0].buyPrice,
          'after_edit_item0_mrp': afterEditPo.items[0].mrp,
          'after_edit_item0_sell_price': afterEditPo.items[0].sellingPrice,
          'list_count': poList.length,
          'list_other_charge': poList.first.otherCharge,
          'list_supplier_name': poList.first.supplierName,
        };

        // ── SCENARIO 3: Sales & GST (Cash Sale) ──
        evidence.currentScenario = 'S3_sales_gst';
        final cartItems = await billingRepo.searchProducts('Coffee');
        final coffeeCartItem = cartItems.firstWhere(
          (c) =>
              c.inventoryId == createdVarProduct.id &&
              (c.variantId == varId || c.variantId == null),
        );
        final sid1 = await billingRepo.initCartSession();
        final cashItem = coffeeCartItem.copyWith(qty: 1);
        final cashTotals = PricingCalculator.calculateBillTotals(
          [cashItem.toPricingInput()],
          const BillDiscount(),
          isGstRegistered: true,
        );
        final confirmedCash = await billingRepo.confirmOrder(
          sessionId: sid1,
          customer: billing.CustomerModel.walkIn(),
          items: [cashItem],
          billTotals: cashTotals,
          payments: [
            PaymentSplitModel(mode: PaymentMode.cash, amount: cashTotals.payable),
          ],
          includeGst: true,
        );
        final reopenedSale = await salesRepo.getSaleById(confirmedCash.id);

        results['S3'] = {
          'order_id': confirmedCash.id,
          'ui_id': reopenedSale?.uiId,
          'item_gst_rate': reopenedSale?.items.first.gstRate,
          'item_taxable': reopenedSale?.items.first.taxableValue,
          'item_gst_amount': reopenedSale?.items.first.gstAmount,
          'payable': reopenedSale?.calculationInfos.payable,
          'total_taxable': reopenedSale?.calculationInfos.totalTaxable,
          'total_gst': reopenedSale?.calculationInfos.totalGst,
        };

        // ── SCENARIO 4: Customer Credit Sale, Partial Payment & Ledger ──
        evidence.currentScenario = 'S4_customer_ledger';
        final createdCust = await customerRepo.createCustomer(
          CustomerModel(
            id: '',
            uiId: '',
            name: 'Buyer $tag',
            phone: '987650${stamp.substring(stamp.length - 4)}',
            address: const CustomerAddress(city: 'Bengaluru'),
            creditInfo: const CreditInfo(enabled: true, limit: 5000),
            createdAt: DateTime.now(),
          ),
        );
        final sid2 = await billingRepo.initCartSession();
        final creditItem = coffeeCartItem.copyWith(qty: 1);
        final creditTotals = PricingCalculator.calculateBillTotals(
          [creditItem.toPricingInput()],
          const BillDiscount(),
          isGstRegistered: true,
        );
        final creditSale = await billingRepo.confirmOrder(
          sessionId: sid2,
          customer: billing.CustomerModel(
            id: createdCust.id,
            name: createdCust.name,
            phone: createdCust.phone ?? '',
            creditLimit: 5000,
          ),
          items: [creditItem],
          billTotals: creditTotals,
          payments: [
            PaymentSplitModel(
              mode: PaymentMode.credit,
              amount: creditTotals.payable,
            ),
          ],
          includeGst: true,
        );
        final custAfterSale = await customerRepo.getCustomerById(createdCust.id);
        final custAfterPay = await customerRepo.recordPayment(
          PaymentCollectionRequest(
            customerId: createdCust.id,
            orderId: creditSale.id,
            invoiceNo: creditSale.uiId,
            amount: 100.0,
            paymentMethod: 'CASH',
            notes: 'Partial $tag',
          ),
        );
        final custOrders = await customerRepo.getCustomerOrders(createdCust.id);
        final ledger = await customerRepo.getClearingHistory(createdCust.id);
        final ledgerRows = CustomerOutstandingCalculator.computeLedgerRows(
          customerOrders: custOrders,
          clearingHistory: ledger,
        );
        results['S4'] = {
          'customer_id': createdCust.id,
          'credit_order_ui_id': creditSale.uiId,
          'outstanding_after_sale': custAfterSale?.outstanding,
          'outstanding_after_payment': custAfterPay.outstanding,
          'ledger_count': ledger.length,
          'ledger_entries': ledger
              .map((e) => {
                    'id': e.id,
                    'type': e.type,
                    'invoice_no': e.invoiceNo,
                    'invoice_is_uuid': _uuidRe.hasMatch(e.invoiceNo ?? ''),
                    'amount': e.clearedAmount,
                    'method': e.paymentMethod,
                    'computed_display': ledgerRows[e.id]?.displayAmount,
                    'computed_running_due':
                        ledgerRows[e.id]?.invoiceOutstanding,
                  })
              .toList(),
        };

        // ── SCENARIO 5: Dashboard (Sync + Stock, GST Payable, ITC) ──
        evidence.currentScenario = 'S5_dashboard';
        try {
          await dashboardRepo.syncDashboard(shopId: shopId);
        } catch (_) {}
        final dash = await dashboardRepo.getDashboardData(
          shopId: shopId,
          period: DashboardPeriod.month,
          isGstRegistered: true,
        );
        results['S5'] = {
          'total_orders': dash.kpis.totalOrders,
          'displayed_revenue': dash.kpis.displayedRevenue,
          'output_gst': dash.kpis.outputGstAmount,
          'input_tax_credit': dash.kpis.inputTaxCredit,
          'net_gst_payable': dash.kpis.netGstPayable,
          'itc_surplus': dash.kpis.itcSurplus,
          'total_purchase': dash.kpis.totalPurchaseAmount,
          'total_purchase_stocks': dash.kpis.totalPurchaseStocks,
          'total_stock_units': dash.inventory.totalStockUnits,
          'total_products': dash.inventory.totalProducts,
        };

        // ── SCENARIO 6: Activity Logs (Readable Names vs UUIDs) ──
        evidence.currentScenario = 'S6_activity_logs';
        final logs = await settingsRepo.getAuditLogs();
        results['S6'] = {
          'count': logs.length,
          'sample': logs.take(10).map((l) => {
                'action': l.action,
                'actor_name': l.actorName,
                'actor_is_uuid': _uuidRe.hasMatch(l.actorName),
                'entity_type': l.entityType,
                'entity_name': l.entityName,
                'entity_is_uuid': _uuidRe.hasMatch(l.entityName),
                'record_ui_id': l.recordUiId,
                'summary': l.summary,
              }).toList(),
        };

        return (
          health: health,
          shopId: shopId,
          shopName: 'Shop $tag',
          reopenedVarProduct: reopenedVarProduct,
          afterEditPo: afterEditPo,
          purchaseRepo: purchaseRepo,
          reopenedSale: reopenedSale!,
          dash: dash,
          ledger: ledger,
          ledgerRows: ledgerRows,
        );
      });

      expect(live, isNotNull);
      final data = live!;

      // ── Widget-Level Flutter UI Verification inside integration test ──
      // Strict assertions on fixed financial calculations (S1, S2, S3, S4)
      expect(data.reopenedVarProduct.gstRate, 18.0);
      expect(data.afterEditPo.subtotal, 623.73);
      expect(data.afterEditPo.totalGst, 112.27);
      expect(data.afterEditPo.grandTotal, 736.0);
      expect(data.afterEditPo.items.first.mrp, 250.0);
      expect(data.afterEditPo.items.first.sellingPrice, 200.0);

      // S3: Order header GST & taxable value derived from items when header omits them
      expect(data.reopenedSale.items.first.gstRate, 18.0);
      expect(data.reopenedSale.calculationInfos.totalTaxable, 169.49);
      expect(data.reopenedSale.calculationInfos.totalGst, 30.51);
      expect(data.reopenedSale.calculationInfos.taxGroups, hasLength(1));
      expect(data.reopenedSale.calculationInfos.taxGroups.first.cgst, 15.26);
      expect(data.reopenedSale.calculationInfos.taxGroups.first.sgst, 15.25);

      // S4: Running balances do NOT double-subtract cleared payment
      final orderPayRow = data.ledger.firstWhere((e) => e.type == 'ORDER_PAYMENT');
      final clearRow = data.ledger.firstWhere((e) => e.type == 'OUTSTANDING_CLEAR');
      expect(data.ledgerRows[orderPayRow.id]?.invoiceOutstanding, 200.0);
      expect(data.ledgerRows[clearRow.id]?.invoiceOutstanding, 100.0);

      // 1. ProductCard (no stock badge / qty + aligned overflow icon)
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('scope-product-card'),
          child: MaterialApp(
            home: Scaffold(
              body: ProductCard(
                product: data.reopenedVarProduct,
                onTap: () {},
                onEdit: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('In Stock'), findsNothing);
      expect(find.text('Out of Stock'), findsNothing);
      final menuRect = tester.getRect(find.byIcon(Icons.more_vert));
      final skuRect = tester.getRect(find.textContaining('SKU:'));
      expect((menuRect.center.dy - skuRect.center.dy).abs(), lessThanOrEqualTo(6.0));

      // 2. PurchaseDetailScreen (no v1 label, supplier name, other charges, variant)
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('scope-purchase-detail'),
          overrides: [
            purchaseRepositoryProvider.overrideWithValue(data.purchaseRepo),
          ],
          child: MaterialApp(
            home: PurchaseDetailScreen(purchaseId: data.afterEditPo.id),
          ),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 50));
        if (find.text(data.afterEditPo.supplierName).evaluate().isNotEmpty) break;
      }
      expect(find.text('v1'), findsNothing);
      expect(find.text(data.afterEditPo.supplierName), findsOneWidget);

      // 3. DashboardHeader (no username) & KpiCardsSection (GST PAYABLE title)
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('scope-dashboard'),
          overrides: [
            authControllerProvider.overrideWith(
              (ref) => _StubAuthController(
                AuthState(
                  user: const UserModel(
                    id: 'u1',
                    name: 'Reg Tester',
                    email: 'test@example.invalid',
                    role: 'ADMIN',
                  ),
                  currentShop: ShopModel(
                    id: data.shopId,
                    name: data.shopName,
                    gstin: '29ABCDE1234F1Z5',
                  ),
                ),
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    const DashboardHeader(),
                    KpiCardsSection(kpis: data.dash.kpis),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Reg Tester'), findsNothing);
      expect(find.text('GST PAYABLE'), findsOneWidget);

      // Persist sanitized evidence JSON
      const outPath = 'build/live_reg_20261228_after_fix_evidence.json';
      await tester.runAsync(() async {
        final f = File(onDevice ? '/sdcard/live_reg_20261228_evidence.json' : outPath);
        await f.parent.create(recursive: true);
        await f.writeAsString(
          const JsonEncoder.withIndent('  ').convert({
            'tag': tag,
            'gateway': 'http://127.0.0.1:8080/api/v1',
            'results': results,
            'sanitized_http_log_count': evidence.records.length,
            'sanitized_http_logs': evidence.records,
          }),
        );
        dio.close(force: true);
      });

      // Print compact results summary to stdout
      debugPrint('=== LIVE-REG-20261228 RESULTS ===');
      debugPrint(const JsonEncoder.withIndent('  ').convert(results));
      debugPrint('=== EVIDENCE WRITTEN: $outPath (${evidence.records.length} calls) ===');
    },
    skip: !onDevice && !const bool.fromEnvironment('LIVE_REG_TEST'),
  );
}

class _DummyAuthRepo implements IAuthRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<dynamic>.value(null);
}

class _StubAuthController extends AuthController {
  _StubAuthController(AuthState initial) : super(_DummyAuthRepo()) {
    state = initial;
  }

  @override
  Future<void> initialize() async {}
}
