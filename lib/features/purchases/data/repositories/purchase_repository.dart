import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../customers/data/models/custom_field.dart';
import '../../../inventory/data/models/stock_movement_model.dart';
import '../../../inventory/data/repositories/inventory_repository.dart';
import '../../../products/data/models/product_model.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../../../suppliers/data/models/supplier_ledger_model.dart';
import '../../../suppliers/data/repositories/supplier_repository.dart';
import '../../utils/purchase_calculator.dart';
import '../models/purchase_model.dart';
import 'api_purchase_repository.dart';

abstract class IPurchaseRepository {
  Future<List<PurchaseModel>> getPurchases({PurchaseFilterModel? filter});
  Future<List<PurchaseModel>> getPurchaseOrders({
    String? searchQuery,
    PurchaseStatus? status,
  });
  Future<List<PurchaseModel>> getPurchasesBySupplier(String supplierId);
  Future<PurchaseModel?> getPurchaseById(String id);

  Future<PurchaseModel> createDirectPurchase(PurchaseModel purchase);
  Future<PurchaseModel> updateDirectPurchase(PurchaseModel purchase);
  Future<PurchaseModel> cancelPurchase(String purchaseId);
  Future<void> deleteDraftPurchase(String purchaseId);

  Future<PurchaseModel> createPurchaseOrder(PurchaseModel po);
  Future<PurchaseModel> updatePurchaseOrder(PurchaseModel po);
  Future<PurchaseModel> createProductionEntry(
    PurchaseModel production, {
    required String location,
    required String supervisor,
    required String referenceNo,
    required String batchNo,
    required String productionStatus,
    required Map<String, double> productionCosts,
  });
  Future<PurchaseModel> receiveGoodsReceipt({
    required String poId,
    required GrnReceiptLogModel receipt,
    PurchaseStatus? manualStatusOverride,
  });

  Future<PurchaseModel> recordPayment({
    required String supplierId,
    required String purchaseId,
    required double amount,
    required PurchasePaymentMethod method,
    String? referenceNo,
    String? notes,
  });

  Future<PurchaseReturnModel> createPurchaseReturn({
    required String purchaseId,
    required List<PurchaseReturnItemModel> items,
    required String reason,
    String? notes,
    PurchasePaymentMethod? refundMethod,
  });

  Future<List<CustomFieldDefinition>> getPurchaseCustomFields();
  Future<CustomFieldDefinition> upsertPurchaseCustomField(CustomFieldDefinition field);
  Future<void> deletePurchaseCustomField(String fieldId);

  Future<List<PurchaseLocalDraft>> getLocalDrafts();
  Future<PurchaseLocalDraft> saveLocalDraft(PurchaseLocalDraft draft);
  Future<void> deleteLocalDraft(String draftId);
}

class MockPurchaseRepository implements IPurchaseRepository {
  final Ref _ref;
  final List<PurchaseModel> _purchases = [];
  final List<CustomFieldDefinition> _customFields = [];
  final List<PurchaseLocalDraft> _localDrafts = [];
  final _random = Random();

  MockPurchaseRepository(this._ref) {
    _seedCustomFields();
    _seedPurchases();
  }

  String _genId(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(9999)}';

  double _round2(double v) => (v * 100).round() / 100.0;

  void _seedCustomFields() {
    _customFields.addAll([
      const CustomFieldDefinition(
        id: 'pur-cf-1',
        fieldName: 'eway_bill_no',
        labelName: 'E-Way Bill Number',
        type: CustomFieldType.text,
        required: false,
        visibleOnline: false,
        hasValues: true,
      ),
      const CustomFieldDefinition(
        id: 'pur-cf-2',
        fieldName: 'qc_passed',
        labelName: 'QC Inspection Passed',
        type: CustomFieldType.boolean,
        required: false,
        visibleOnline: false,
        hasValues: false,
      ),
    ]);
  }

  void _seedPurchases() {
    final now = DateTime.now();

    // 1. Completed & Paid Direct Purchase (sup-001)
    _purchases.add(
      PurchaseModel(
        id: 'pur-001',
        uiId: 'PUR-2026-081',
        version: 'v1',
        type: PurchaseRecordType.direct,
        status: PurchaseStatus.completed,
        paymentStatus: PurchasePaymentStatus.paid,
        supplierId: 'sup-001',
        supplierName: 'Metro Cash & Carry Wholesale',
        invoiceNo: 'INV-MCC-881',
        purchaseDate: now.subtract(const Duration(days: 10)),
        gstMode: GstPricingMode.exclusive,
        isGstRegistered: true,
        chargeAllocationMethod: ChargeAllocationMethod.byValue,
        transportCharge: 450.0,
        otherCharge: 0.0,
        subtotal: 45904.76,
        totalGst: 2295.24,
        grandTotal: 48200.0,
        paidAmount: 48200.0,
        paymentMethod: PurchasePaymentMethod.bank,
        paymentReferenceNo: 'NEFT882104',
        warehouse: 'Main Warehouse',
        storageLocation: 'Aisle 2 - Shelf B3',
        notes: 'NEFT settled on delivery',
        items: const [
          PurchaseItemModel(
            id: 'pi-001',
            productId: 'prod-001',
            name: 'Tata Sampann Organic Turmeric Powder',
            sku: 'TAT-TURM-500',
            barcode: '8901030891234',
            category: 'Groceries',
            unit: 'Packet (500g)',
            quantity: 350,
            stocksBefore: 20,
            stocksAfter: 370,
            buyPrice: 131.16,
            sellingPrice: 185.0,
            mrp: 210.0,
            gstRate: 5.0,
            allocatedCharge: 450.0,
            landedCostPerUnit: 132.45,
          ),
        ],
        createdAt: now.subtract(const Duration(days: 10)),
        updatedAt: now.subtract(const Duration(days: 9)),
      ),
    );

    // 2. Completed & Unpaid Direct Purchase (sup-001)
    _purchases.add(
      PurchaseModel(
        id: 'pur-002',
        uiId: 'PUR-2026-084',
        version: 'v1',
        type: PurchaseRecordType.direct,
        status: PurchaseStatus.completed,
        paymentStatus: PurchasePaymentStatus.pending,
        supplierId: 'sup-001',
        supplierName: 'Metro Cash & Carry Wholesale',
        invoiceNo: 'INV-MCC-904',
        purchaseDate: now.subtract(const Duration(days: 2)),
        gstMode: GstPricingMode.inclusive,
        isGstRegistered: true,
        chargeAllocationMethod: ChargeAllocationMethod.byValue,
        transportCharge: 200.0,
        otherCharge: 100.0,
        subtotal: 27047.62,
        totalGst: 1352.38,
        grandTotal: 28400.0,
        paidAmount: 0.0,
        paymentMethod: PurchasePaymentMethod.none,
        warehouse: 'Main Warehouse',
        items: const [
          PurchaseItemModel(
            id: 'pi-002',
            productId: 'prod-001',
            name: 'Tata Sampann Organic Turmeric Powder',
            sku: 'TAT-TURM-500',
            barcode: '8901030891234',
            category: 'Groceries',
            unit: 'Packet (500g)',
            quantity: 100,
            stocksBefore: 10,
            stocksAfter: 110,
            buyPrice: 142.0,
            sellingPrice: 185.0,
            mrp: 210.0,
            gstRate: 5.0,
            allocatedCharge: 150.0,
            landedCostPerUnit: 136.74,
          ),
          PurchaseItemModel(
            id: 'pi-003',
            productId: 'prod-006',
            name: 'Prestige Iris 750 Watt Mixer Grinder',
            sku: 'PRS-IRIS-750',
            category: 'Home Appliances',
            unit: 'Box',
            quantity: 5,
            stocksBefore: 2,
            stocksAfter: 7,
            buyPrice: 2840.0,
            sellingPrice: 3499.0,
            mrp: 4195.0,
            gstRate: 18.0,
            allocatedCharge: 150.0,
            landedCostPerUnit: 2436.78,
          ),
        ],
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now.subtract(const Duration(days: 2)),
      ),
    );

    // 3. Direct Purchase with Serial Tracking & Linked Return (sup-002)
    _purchases.add(
      PurchaseModel(
        id: 'pur-003',
        uiId: 'PUR-2026-079',
        version: 'v1',
        type: PurchaseRecordType.direct,
        status: PurchaseStatus.completed,
        paymentStatus: PurchasePaymentStatus.partial,
        supplierId: 'sup-002',
        supplierName: 'Siddhi Vinayak Electronics',
        invoiceNo: 'INV-SVE-312',
        purchaseDate: now.subtract(const Duration(days: 7)),
        gstMode: GstPricingMode.exclusive,
        isGstRegistered: true,
        chargeAllocationMethod: ChargeAllocationMethod.equally,
        transportCharge: 500.0,
        subtotal: 125423.73,
        totalGst: 22576.27,
        grandTotal: 148000.0,
        paidAmount: 65000.0,
        totalReturnAmount: 19000.0,
        paymentMethod: PurchasePaymentMethod.upi,
        paymentReferenceNo: 'UPI442198',
        warehouse: 'Main Warehouse',
        storageLocation: 'Secure Cabinet B',
        items: const [
          PurchaseItemModel(
            id: 'pi-004',
            productId: 'prod-004',
            name: 'OnePlus Nord CE 3 5G (128GB)',
            sku: 'OPL-NCE3-128',
            barcode: '6921815620055',
            category: 'Electronics',
            unit: 'Box',
            quantity: 4,
            returnedQty: 1,
            stocksBefore: 2,
            stocksAfter: 6,
            buyPrice: 16101.69,
            sellingPrice: 24999.0,
            mrp: 26999.0,
            gstRate: 18.0,
            allocatedCharge: 250.0,
            landedCostPerUnit: 16164.19,
            serialTracking: true,
            serialNumbers: ['OPNCE3-101', 'OPNCE3-102', 'OPNCE3-103', 'OPNCE3-104'],
          ),
          PurchaseItemModel(
            id: 'pi-005',
            productId: 'prod-005',
            name: 'Sony WH-1000XM5 Wireless Headphones',
            sku: 'SNY-XM5-BLK',
            category: 'Electronics',
            unit: 'Box',
            quantity: 3,
            stocksBefore: 3,
            stocksAfter: 6,
            buyPrice: 20338.98,
            sellingPrice: 27990.0,
            mrp: 34990.0,
            gstRate: 18.0,
            allocatedCharge: 250.0,
            landedCostPerUnit: 20422.31,
          ),
        ],
        returns: [
          PurchaseReturnModel(
            id: 'pret-001',
            uiId: 'PRET-2026-014',
            purchaseId: 'pur-003',
            supplierId: 'sup-002',
            status: 'COMPLETED',
            reason: 'Damaged Goods',
            notes: 'Box seal broken on 1 handset unit',
            items: const [
              PurchaseReturnItemModel(
                purchaseItemId: 'pi-004',
                productId: 'prod-004',
                productName: 'OnePlus Nord CE 3 5G (128GB)',
                unit: 'Box',
                returnedQty: 1,
                unitBuyPrice: 16101.69,
                gstRate: 18.0,
                baseAmount: 16101.69,
                gstAmount: 2898.31,
                lineReturnTotal: 19000.0,
              ),
            ],
            baseAmount: 16101.69,
            gstAmount: 2898.31,
            returnValue: 19000.0,
            adjustedAgainstOutstanding: 19000.0,
            cashRefund: 0.0,
            createdAt: now.subtract(const Duration(days: 4)),
          ),
        ],
        createdAt: now.subtract(const Duration(days: 7)),
        updatedAt: now.subtract(const Duration(days: 4)),
      ),
    );

    // 4. Batch-tracked Direct Purchase with Partial Payment (sup-004)
    _purchases.add(
      PurchaseModel(
        id: 'pur-004',
        uiId: 'PUR-2026-082',
        version: 'v1',
        type: PurchaseRecordType.direct,
        status: PurchaseStatus.completed,
        paymentStatus: PurchasePaymentStatus.partial,
        supplierId: 'sup-004',
        supplierName: 'Kaveri Dairy & Cold Supply',
        invoiceNo: 'INV-KD-119',
        purchaseDate: now.subtract(const Duration(days: 5)),
        gstMode: GstPricingMode.inclusive,
        isGstRegistered: true,
        chargeAllocationMethod: ChargeAllocationMethod.none,
        subtotal: 23437.50,
        totalGst: 2812.50,
        grandTotal: 26250.0,
        paidAmount: 15000.0,
        paymentMethod: PurchasePaymentMethod.cash,
        warehouse: 'Cold Storage',
        storageLocation: 'Cold Storage / Shelf B',
        items: [
          PurchaseItemModel(
            id: 'pi-006',
            productId: 'prod-003',
            name: 'Amul Pasteurised Butter 500g',
            sku: 'AML-BTR-500',
            category: 'Dairy & Cold',
            unit: 'Brick (500g)',
            quantity: 100,
            stocksBefore: 25,
            stocksAfter: 125,
            buyPrice: 262.50,
            sellingPrice: 275.0,
            mrp: 285.0,
            gstRate: 12.0,
            landedCostPerUnit: 234.38,
            batchTracking: true,
            batchId: 'batch-002',
            batchNumber: 'BTR-2026-B2',
            mfgDate: now.subtract(const Duration(days: 15)),
            expDate: now.add(const Duration(days: 165)),
            storageLocation: 'Cold Storage / Shelf B',
          ),
        ],
        createdAt: now.subtract(const Duration(days: 5)),
        updatedAt: now.subtract(const Duration(days: 5)),
      ),
    );

    // 5. Draft Purchase (sup-003)
    _purchases.add(
      PurchaseModel(
        id: 'pur-005',
        uiId: 'PUR-2026-085',
        version: 'v1',
        type: PurchaseRecordType.direct,
        status: PurchaseStatus.draft,
        paymentStatus: PurchasePaymentStatus.draft,
        supplierId: 'sup-003',
        supplierName: 'Sri Krishna Agro Traders',
        invoiceNo: 'DRAFT-SKA-01',
        purchaseDate: now.subtract(const Duration(days: 1)),
        gstMode: GstPricingMode.inclusive,
        isGstRegistered: true,
        subtotal: 12380.95,
        totalGst: 619.05,
        grandTotal: 13000.0,
        paidAmount: 0.0,
        items: const [
          PurchaseItemModel(
            id: 'pi-007',
            productId: 'prod-001',
            name: 'Tata Sampann Organic Turmeric Powder',
            sku: 'TAT-TURM-500',
            category: 'Groceries',
            unit: 'Packet (500g)',
            quantity: 100,
            buyPrice: 130.0,
            sellingPrice: 185.0,
            mrp: 210.0,
            gstRate: 5.0,
            landedCostPerUnit: 123.81,
          ),
        ],
        createdAt: now.subtract(const Duration(days: 1)),
        updatedAt: now.subtract(const Duration(days: 1)),
      ),
    );

    // 6. Cancelled Purchase (sup-005)
    _purchases.add(
      PurchaseModel(
        id: 'pur-006',
        uiId: 'PUR-2026-077',
        version: 'v1',
        type: PurchaseRecordType.direct,
        status: PurchaseStatus.cancelled,
        paymentStatus: PurchasePaymentStatus.cancelled,
        supplierId: 'sup-005',
        supplierName: 'Southern Textile Mills Pvt Ltd',
        invoiceNo: 'INV-STM-402',
        purchaseDate: now.subtract(const Duration(days: 12)),
        gstMode: GstPricingMode.exclusive,
        isGstRegistered: true,
        subtotal: 17000.0,
        totalGst: 2040.0,
        grandTotal: 19040.0,
        paidAmount: 0.0,
        notes: 'Duplicate invoice entry cancelled',
        items: const [
          PurchaseItemModel(
            id: 'pi-008',
            productId: 'prod-002',
            variantId: 'var-001',
            name: 'Nike Dri-FIT Running T-Shirt',
            variantName: 'Black / M',
            sku: 'NKE-DF-TEE-BLK-M',
            category: 'Apparel',
            unit: 'Pieces',
            quantity: 20,
            buyPrice: 850.0,
            sellingPrice: 1499.0,
            mrp: 1899.0,
            gstRate: 12.0,
            landedCostPerUnit: 850.0,
          ),
        ],
        createdAt: now.subtract(const Duration(days: 12)),
        updatedAt: now.subtract(const Duration(days: 11)),
      ),
    );

    // 7. Purchase Order (PO) — PENDING (0 received)
    _purchases.add(
      PurchaseModel(
        id: 'po-001',
        uiId: 'PO-2026-080',
        poReference: 'PO-2026-080',
        type: PurchaseRecordType.poCreate,
        status: PurchaseStatus.pending,
        paymentStatus: PurchasePaymentStatus.pending,
        supplierId: 'sup-002',
        supplierName: 'Siddhi Vinayak Electronics',
        purchaseDate: now.subtract(const Duration(days: 2)),
        gstMode: GstPricingMode.exclusive,
        isGstRegistered: true,
        subtotal: 105084.75,
        totalGst: 18915.25,
        grandTotal: 124000.0,
        paidAmount: 0.0,
        items: const [
          PurchaseItemModel(
            id: 'po-item-1',
            productId: 'prod-004',
            name: 'OnePlus Nord CE 3 5G (128GB)',
            sku: 'OPL-NCE3-128',
            unit: 'Box',
            quantity: 3,
            receivedQty: 0,
            buyPrice: 16500.0,
            sellingPrice: 24999.0,
            mrp: 26999.0,
            gstRate: 18.0,
            serialTracking: true,
          ),
          PurchaseItemModel(
            id: 'po-item-2',
            productId: 'prod-005',
            name: 'Sony WH-1000XM5 Wireless Headphones',
            sku: 'SNY-XM5-BLK',
            unit: 'Box',
            quantity: 3,
            receivedQty: 0,
            buyPrice: 18500.0,
            sellingPrice: 27990.0,
            mrp: 34990.0,
            gstRate: 18.0,
          ),
        ],
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now.subtract(const Duration(days: 2)),
      ),
    );

    // 8. Purchase Order (PO) — PARTIAL (10 of 25 received)
    _purchases.add(
      PurchaseModel(
        id: 'po-002',
        uiId: 'PO-2026-078',
        poReference: 'PO-2026-078',
        type: PurchaseRecordType.poCreate,
        status: PurchaseStatus.partial,
        paymentStatus: PurchasePaymentStatus.partial,
        supplierId: 'sup-005',
        supplierName: 'Southern Textile Mills Pvt Ltd',
        purchaseDate: now.subtract(const Duration(days: 6)),
        gstMode: GstPricingMode.exclusive,
        isGstRegistered: true,
        subtotal: 21250.0,
        totalGst: 2550.0,
        grandTotal: 23800.0,
        paidAmount: 9520.0,
        items: const [
          PurchaseItemModel(
            id: 'po-item-3',
            productId: 'prod-002',
            variantId: 'var-002',
            name: 'Nike Dri-FIT Running T-Shirt',
            variantName: 'Black / L',
            sku: 'NKE-DF-TEE-BLK-L',
            unit: 'Pieces',
            quantity: 15,
            receivedQty: 10,
            buyPrice: 850.0,
            sellingPrice: 1499.0,
            mrp: 1899.0,
            gstRate: 12.0,
          ),
          PurchaseItemModel(
            id: 'po-item-4',
            productId: 'prod-002',
            variantId: 'var-003',
            name: 'Nike Dri-FIT Running T-Shirt',
            variantName: 'Navy / M',
            sku: 'NKE-DF-TEE-NVY-M',
            unit: 'Pieces',
            quantity: 10,
            receivedQty: 0,
            buyPrice: 850.0,
            sellingPrice: 1499.0,
            mrp: 1899.0,
            gstRate: 12.0,
          ),
        ],
        receiptLogs: [
          GrnReceiptLogModel(
            id: 'grn-001',
            grnNumber: 'GRN-2026-019',
            poId: 'po-002',
            receiptDate: now.subtract(const Duration(days: 4)),
            warehouse: 'Main Warehouse',
            receivedBy: 'Store Manager',
            invoiceNo: 'INV-STM-398',
            notes: 'First partial shipment received',
            subtotal: 8500.0,
            gstAmount: 1020.0,
            grandTotal: 9520.0,
            paymentMethod: PurchasePaymentMethod.bank,
            paidAmount: 9520.0,
            items: const [
              PurchaseItemModel(
                id: 'po-item-3',
                productId: 'prod-002',
                variantId: 'var-002',
                name: 'Nike Dri-FIT Running T-Shirt',
                variantName: 'Black / L',
                sku: 'NKE-DF-TEE-BLK-L',
                unit: 'Pieces',
                quantity: 10,
                receivedQty: 10,
                buyPrice: 850.0,
                sellingPrice: 1499.0,
                mrp: 1899.0,
                gstRate: 12.0,
              ),
            ],
          ),
        ],
        createdAt: now.subtract(const Duration(days: 6)),
        updatedAt: now.subtract(const Duration(days: 4)),
      ),
    );

    // 9. Purchase Order (PO) — COMPLETED
    _purchases.add(
      PurchaseModel(
        id: 'po-003',
        uiId: 'PO-2026-072',
        poReference: 'PO-2026-072',
        type: PurchaseRecordType.poCreate,
        status: PurchaseStatus.completed,
        paymentStatus: PurchasePaymentStatus.paid,
        supplierId: 'sup-003',
        supplierName: 'Sri Krishna Agro Traders',
        invoiceNo: 'INV-SKA-182',
        purchaseDate: now.subtract(const Duration(days: 15)),
        gstMode: GstPricingMode.inclusive,
        isGstRegistered: true,
        subtotal: 17619.05,
        totalGst: 880.95,
        grandTotal: 18500.0,
        paidAmount: 18500.0,
        items: const [
          PurchaseItemModel(
            id: 'po-item-5',
            productId: 'prod-001',
            name: 'Tata Sampann Organic Turmeric Powder',
            sku: 'TAT-TURM-500',
            unit: 'Packet (500g)',
            quantity: 140,
            receivedQty: 140,
            buyPrice: 132.14,
            sellingPrice: 185.0,
            mrp: 210.0,
            gstRate: 5.0,
          ),
        ],
        receiptLogs: [
          GrnReceiptLogModel(
            id: 'grn-002',
            grnNumber: 'GRN-2026-011',
            poId: 'po-003',
            receiptDate: now.subtract(const Duration(days: 14)),
            warehouse: 'Main Warehouse',
            invoiceNo: 'INV-SKA-182',
            subtotal: 17619.05,
            gstAmount: 880.95,
            grandTotal: 18500.0,
            paymentMethod: PurchasePaymentMethod.cash,
            paidAmount: 18500.0,
            items: const [
              PurchaseItemModel(
                id: 'po-item-5',
                productId: 'prod-001',
                name: 'Tata Sampann Organic Turmeric Powder',
                sku: 'TAT-TURM-500',
                unit: 'Packet (500g)',
                quantity: 140,
                receivedQty: 140,
                buyPrice: 132.14,
                sellingPrice: 185.0,
                mrp: 210.0,
                gstRate: 5.0,
              ),
            ],
          ),
        ],
        createdAt: now.subtract(const Duration(days: 15)),
        updatedAt: now.subtract(const Duration(days: 14)),
      ),
    );
  }

  @override
  Future<List<PurchaseModel>> getPurchases({PurchaseFilterModel? filter}) async {
    await Future.delayed(const Duration(milliseconds: 120));
    Iterable<PurchaseModel> result = _purchases.where((p) => p.type != PurchaseRecordType.poCreate);

    if (filter != null) {
      if (filter.kpiTab == PurchaseKpiTab.outstanding) {
        result = result.where((p) => p.effectiveOutstanding > 0.009);
      } else if (filter.kpiTab == PurchaseKpiTab.returns) {
        result = result.where((p) => p.hasReturns);
      } else if (filter.kpiTab == PurchaseKpiTab.cancelled) {
        result = result.where((p) => p.status == PurchaseStatus.cancelled);
      }

      final q = filter.searchQuery.trim().toLowerCase();
      if (q.isNotEmpty) {
        result = result.where((p) =>
            p.uiId.toLowerCase().contains(q) ||
            p.invoiceNo.toLowerCase().contains(q) ||
            (p.poReference?.toLowerCase().contains(q) ?? false) ||
            p.supplierName.toLowerCase().contains(q) ||
            p.items.any((i) => i.name.toLowerCase().contains(q)));
      }

      if (filter.status != null) {
        result = result.where((p) => p.status == filter.status);
      }
      if (filter.paymentStatus != null) {
        result = result.where((p) => p.paymentStatus == filter.paymentStatus);
      }
      if (filter.supplierId != null && filter.supplierId!.isNotEmpty) {
        result = result.where((p) => p.supplierId == filter.supplierId);
      }
      if (filter.paymentMethod != null) {
        result = result.where((p) => p.paymentMethod == filter.paymentMethod);
      }
      if (filter.fromDate != null) {
        final start = DateTime(filter.fromDate!.year, filter.fromDate!.month, filter.fromDate!.day);
        result = result.where((p) => !p.purchaseDate.isBefore(start));
      }
      if (filter.toDate != null) {
        final end = DateTime(filter.toDate!.year, filter.toDate!.month, filter.toDate!.day, 23, 59, 59);
        result = result.where((p) => !p.purchaseDate.isAfter(end));
      }
    }

    return result.toList()..sort((a, b) => b.purchaseDate.compareTo(a.purchaseDate));
  }

  @override
  Future<List<PurchaseModel>> getPurchaseOrders({
    String? searchQuery,
    PurchaseStatus? status,
  }) async {
    await Future.delayed(const Duration(milliseconds: 100));
    Iterable<PurchaseModel> result = _purchases.where((p) => p.type == PurchaseRecordType.poCreate);

    if (status != null) {
      result = result.where((p) => p.status == status);
    }

    final q = searchQuery?.trim().toLowerCase() ?? '';
    if (q.isNotEmpty) {
      result = result.where((p) =>
          (p.poReference ?? p.uiId).toLowerCase().contains(q) ||
          p.supplierName.toLowerCase().contains(q) ||
          p.items.any((i) => i.name.toLowerCase().contains(q)));
    }

    return result.toList()..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  @override
  Future<PurchaseModel> createProductionEntry(
    PurchaseModel production, {
    required String location,
    required String supervisor,
    required String referenceNo,
    required String batchNo,
    required String productionStatus,
    required Map<String, double> productionCosts,
  }) async {
    if (production.items.isEmpty) {
      throw ArgumentError('Add at least one finished product.');
    }
    if (batchNo.trim().isEmpty) {
      throw ArgumentError('Production batch number is required.');
    }
    final now = DateTime.now();
    final created = production.copyWith(
      id: _genId('prd'),
      uiId: 'PRD-${now.year}-${_purchases.length + 101}',
      type: PurchaseRecordType.production,
      supplierId: 'INTERNAL_PRODUCTION',
      supplierName: 'Internal Workshop',
      status: PurchaseStatus.completed,
      paymentStatus: PurchasePaymentStatus.paid,
      createdAt: now,
      updatedAt: now,
    );
    _purchases.insert(0, created);
    return created;
  }

  @override
  Future<List<PurchaseModel>> getPurchasesBySupplier(String supplierId) async {
    await Future.delayed(const Duration(milliseconds: 80));
    return _purchases.where((p) => p.supplierId == supplierId).toList()
      ..sort((a, b) => b.purchaseDate.compareTo(a.purchaseDate));
  }

  @override
  Future<PurchaseModel?> getPurchaseById(String id) async {
    await Future.delayed(const Duration(milliseconds: 60));
    try {
      return _purchases.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }

  void _validatePurchaseCommon(PurchaseModel purchase, {required bool isPo}) {
    if (purchase.supplierId.trim().isEmpty) {
      throw ArgumentError('Please select a supplier.');
    }
    if (!isPo && purchase.status != PurchaseStatus.draft && purchase.invoiceNo.trim().isEmpty) {
      throw ArgumentError('Supplier invoice number is required.');
    }
    if (purchase.items.isEmpty) {
      throw ArgumentError('Please add at least one product.');
    }
    for (final item in purchase.items) {
      if (item.quantity <= 0) {
        throw ArgumentError('Quantity must be greater than 0 for "${item.name}".');
      }
      if (item.mrp != null && item.mrp! > 0 && item.sellingPrice > item.mrp!) {
        throw ArgumentError(
          'Selling price (₹${item.sellingPrice.toStringAsFixed(2)}) cannot exceed MRP (₹${item.mrp!.toStringAsFixed(2)}) for "${item.name}".',
        );
      }
      if (!isPo && purchase.status != PurchaseStatus.draft) {
        if (item.batchTracking) {
          if ((item.batchNumber == null || item.batchNumber!.trim().isEmpty) &&
              (item.batchId == null || item.batchId!.isEmpty)) {
            throw ArgumentError('Batch number is required for "${item.name}".');
          }
          if (item.mfgDate != null && item.expDate != null && item.expDate!.isBefore(item.mfgDate!)) {
            throw ArgumentError('Expiry date cannot be earlier than manufacturing date for "${item.name}".');
          }
        }
        if (item.serialTracking) {
          final qtyInt = item.quantity.round();
          if (item.serialNumbers.length != qtyInt) {
            throw ArgumentError(
              'Expected $qtyInt serial numbers for "${item.name}", got ${item.serialNumbers.length}.',
            );
          }
        }
      }
    }
    if (!isPo &&
        purchase.status != PurchaseStatus.draft &&
        purchase.paymentMethod != PurchasePaymentMethod.none &&
        purchase.paidAmount <= 0) {
      throw ArgumentError('Paid amount must be greater than 0 when a payment method is selected.');
    }
  }

  @override
  Future<PurchaseModel> createDirectPurchase(PurchaseModel purchase) async {
    await Future.delayed(const Duration(milliseconds: 200));
    _validatePurchaseCommon(purchase, isPo: false);

    final id = purchase.id.isNotEmpty ? purchase.id : _genId('pur');
    final nextSeq = 86 + _purchases.length;
    final uiId = purchase.uiId.isNotEmpty ? purchase.uiId : 'PUR-${DateTime.now().year}-${nextSeq.toString().padLeft(3, '0')}';

    final payStatus = PurchaseCalculator.derivePaymentStatus(
      status: purchase.status,
      effectiveNetTotal: purchase.grandTotal,
      paidAmount: purchase.paidAmount,
    );

    final enrichedItems = <PurchaseItemModel>[];
    final productRepo = _ref.read(productRepositoryProvider);

    for (final item in purchase.items) {
      double? before;
      double? after;
      final prod = await productRepo.getProductById(item.productId);
      if (prod != null) {
        before = prod.effectiveStock;
        after = purchase.status == PurchaseStatus.completed ? before + item.quantity : before;
      }
      enrichedItems.add(item.copyWith(stocksBefore: before, stocksAfter: after));
    }

    final created = purchase.copyWith(
      id: id,
      uiId: uiId,
      type: PurchaseRecordType.direct,
      paymentStatus: payStatus,
      items: enrichedItems,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    _purchases.insert(0, created);

    if (created.status == PurchaseStatus.completed) {
      await _applyStockAndLedgerForDirect(created);
    }

    return created;
  }

  Future<void> _applyStockAndLedgerForDirect(PurchaseModel purchase) async {
    final supplierRepo = _ref.read(supplierRepositoryProvider);
    final outstandingImpact = _round2(max(0.0, purchase.grandTotal - purchase.paidAmount));

    await supplierRepo.applyPurchaseBalanceDelta(
      supplierId: purchase.supplierId,
      outstandingDelta: outstandingImpact,
      purchasesCountDelta: 1,
      purchasedAmountDelta: purchase.grandTotal,
      paidAmountDelta: purchase.paidAmount,
    );

    await supplierRepo.appendLedgerEntry(
      SupplierLedgerEntry(
        id: _genId('sled'),
        supplierId: purchase.supplierId,
        purchaseId: purchase.id,
        referenceNo: purchase.invoiceNo.isNotEmpty ? purchase.invoiceNo : purchase.uiId,
        type: SupplierLedgerEntryType.purchase,
        amount: purchase.grandTotal,
        notes: 'Direct Purchase ${purchase.uiId}',
        timestamp: purchase.purchaseDate,
      ),
    );

    if (purchase.paidAmount > 0) {
      await supplierRepo.appendLedgerEntry(
        SupplierLedgerEntry(
          id: _genId('sled'),
          supplierId: purchase.supplierId,
          purchaseId: purchase.id,
          referenceNo: 'PAY-${purchase.uiId}',
          type: SupplierLedgerEntryType.payment,
          amount: purchase.paidAmount,
          paymentMethod: purchase.paymentMethod.apiValue,
          transactionRef: purchase.paymentReferenceNo,
          notes: 'Initial payment on purchase ${purchase.invoiceNo}',
          timestamp: purchase.purchaseDate.add(const Duration(seconds: 1)),
        ),
      );
    }

    await _syncInventoryAndProducts(
      items: purchase.items,
      sign: 1,
      referenceNo: purchase.uiId,
      supplierName: purchase.supplierName,
      purchaseDate: purchase.purchaseDate,
      movementType: MovementType.purchase,
      destinationLocation: purchase.warehouse ?? 'Main Warehouse',
      notes: 'Direct purchase inward (${purchase.invoiceNo})',
    );
  }

  @override
  Future<PurchaseModel> updateDirectPurchase(PurchaseModel purchase) async {
    await Future.delayed(const Duration(milliseconds: 200));
    final idx = _purchases.indexWhere((p) => p.id == purchase.id);
    if (idx == -1) throw StateError('Purchase not found');
    final previous = _purchases[idx];

    if (previous.hasReturns) {
      throw StateError('Cannot edit purchase because items have already been returned.');
    }
    if (previous.status == PurchaseStatus.cancelled) {
      throw StateError('Cancelled purchases cannot be edited.');
    }
    _validatePurchaseCommon(purchase, isPo: false);

    final supplierRepo = _ref.read(supplierRepositoryProvider);

    // Reverse previous stock & supplier effects if it was completed
    if (previous.status == PurchaseStatus.completed) {
      await supplierRepo.applyPurchaseBalanceDelta(
        supplierId: previous.supplierId,
        outstandingDelta: -(max(0.0, previous.grandTotal - previous.paidAmount)),
        purchasesCountDelta: -1,
        purchasedAmountDelta: -previous.grandTotal,
        paidAmountDelta: -previous.paidAmount,
      );
      await _syncInventoryAndProducts(
        items: previous.items,
        sign: -1,
        referenceNo: '${previous.uiId}-REV',
        supplierName: previous.supplierName,
        purchaseDate: DateTime.now(),
        movementType: MovementType.purchaseUpdate,
        notes: 'Purchase edit stock reversal (${previous.uiId})',
      );
    }

    if (previous.supplierId != purchase.supplierId) {
      await supplierRepo.moveSupplierHistory(
        fromSupplierId: previous.supplierId,
        toSupplierId: purchase.supplierId,
        purchaseId: previous.id,
      );
    }

    final versionNum = int.tryParse(previous.version.replaceAll(RegExp(r'[^0-9]'), '')) ?? 1;
    final nextVersion = purchase.status == PurchaseStatus.completed
        ? 'v${versionNum + 1}'
        : previous.version;
    final payStatus = PurchaseCalculator.derivePaymentStatus(
      status: purchase.status,
      effectiveNetTotal: purchase.grandTotal,
      paidAmount: purchase.paidAmount,
    );

    final updated = purchase.copyWith(
      version: nextVersion,
      paymentStatus: payStatus,
      updatedAt: DateTime.now(),
    );
    _purchases[idx] = updated;

    if (updated.status == PurchaseStatus.completed) {
      await supplierRepo.applyPurchaseBalanceDelta(
        supplierId: updated.supplierId,
        outstandingDelta: _round2(max(0.0, updated.grandTotal - updated.paidAmount)),
        purchasesCountDelta: 1,
        purchasedAmountDelta: updated.grandTotal,
        paidAmountDelta: updated.paidAmount,
      );
      await _syncInventoryAndProducts(
        items: updated.items,
        sign: 1,
        referenceNo: updated.uiId,
        supplierName: updated.supplierName,
        purchaseDate: DateTime.now(),
        movementType: MovementType.purchaseUpdate,
        destinationLocation: updated.warehouse ?? 'Main Warehouse',
        notes: 'Purchase updated (${updated.uiId} $nextVersion)',
      );
    }

    return updated;
  }

  @override
  Future<PurchaseModel> cancelPurchase(String purchaseId) async {
    await Future.delayed(const Duration(milliseconds: 180));
    final idx = _purchases.indexWhere((p) => p.id == purchaseId);
    if (idx == -1) throw StateError('Purchase not found');
    final existing = _purchases[idx];
    if (existing.status == PurchaseStatus.cancelled) {
      return existing;
    }

    final supplierRepo = _ref.read(supplierRepositoryProvider);
    if (existing.status == PurchaseStatus.completed) {
      final outstandingToReverse = existing.effectiveOutstanding;
      await supplierRepo.applyPurchaseBalanceDelta(
        supplierId: existing.supplierId,
        outstandingDelta: -outstandingToReverse,
        purchasesCountDelta: -1,
        purchasedAmountDelta: -existing.grandTotal,
        paidAmountDelta: -existing.paidAmount,
      );
      await supplierRepo.appendLedgerEntry(
        SupplierLedgerEntry(
          id: _genId('sled'),
          supplierId: existing.supplierId,
          purchaseId: existing.id,
          referenceNo: 'CAN-${existing.uiId}',
          type: SupplierLedgerEntryType.balanceDecrement,
          amount: outstandingToReverse,
          notes: 'Purchase ${existing.uiId} cancelled',
          timestamp: DateTime.now(),
        ),
      );
      await _syncInventoryAndProducts(
        items: existing.items,
        sign: -1,
        referenceNo: existing.uiId,
        supplierName: existing.supplierName,
        purchaseDate: DateTime.now(),
        movementType: MovementType.purchaseCancel,
        notes: 'Stock reversed on purchase cancellation (${existing.uiId})',
      );
    }

    final cancelled = existing.copyWith(
      status: PurchaseStatus.cancelled,
      paymentStatus: PurchasePaymentStatus.cancelled,
      updatedAt: DateTime.now(),
    );
    _purchases[idx] = cancelled;
    return cancelled;
  }

  @override
  Future<void> deleteDraftPurchase(String purchaseId) async {
    await Future.delayed(const Duration(milliseconds: 120));
    final idx = _purchases.indexWhere((p) => p.id == purchaseId);
    if (idx == -1) throw StateError('Purchase not found');
    if (_purchases[idx].status != PurchaseStatus.draft) {
      throw StateError('Only draft purchases can be deleted.');
    }
    _purchases.removeAt(idx);
  }

  @override
  Future<PurchaseModel> createPurchaseOrder(PurchaseModel po) async {
    await Future.delayed(const Duration(milliseconds: 200));
    _validatePurchaseCommon(po, isPo: true);

    final id = po.id.isNotEmpty ? po.id : _genId('po');
    final nextSeq = 81 + _purchases.where((p) => p.type == PurchaseRecordType.poCreate).length;
    final poRef = (po.poReference != null && po.poReference!.isNotEmpty)
        ? po.poReference!
        : 'PO-${DateTime.now().year}-${nextSeq.toString().padLeft(3, '0')}';

    final created = po.copyWith(
      id: id,
      uiId: poRef,
      poReference: poRef,
      type: PurchaseRecordType.poCreate,
      status: PurchaseStatus.pending,
      paymentStatus: PurchaseCalculator.derivePaymentStatus(
        status: PurchaseStatus.pending,
        effectiveNetTotal: po.grandTotal,
        paidAmount: po.paidAmount,
      ),
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    _purchases.insert(0, created);
    return created;
  }

  @override
  Future<PurchaseModel> updatePurchaseOrder(PurchaseModel po) async {
    await Future.delayed(const Duration(milliseconds: 180));
    _validatePurchaseCommon(po, isPo: true);
    final idx = _purchases.indexWhere((p) => p.id == po.id);
    if (idx == -1) throw StateError('Purchase Order not found');
    final updated = po.copyWith(updatedAt: DateTime.now());
    _purchases[idx] = updated;
    return updated;
  }

  @override
  Future<PurchaseModel> receiveGoodsReceipt({
    required String poId,
    required GrnReceiptLogModel receipt,
    PurchaseStatus? manualStatusOverride,
  }) async {
    await Future.delayed(const Duration(milliseconds: 220));
    final idx = _purchases.indexWhere((p) => p.id == poId);
    if (idx == -1) throw StateError('Purchase Order not found');
    final po = _purchases[idx];

    if (receipt.warehouse.trim().isEmpty) {
      throw ArgumentError('Warehouse location is required.');
    }
    if (receipt.items.isEmpty) {
      throw ArgumentError('Enter received quantity for at least one item.');
    }

    final Map<String, double> receivingNow = {};
    for (final recItem in receipt.items) {
      final poItem = po.items.firstWhere(
        (i) => i.id == recItem.id,
        orElse: () => throw ArgumentError('Item "${recItem.name}" does not belong to this PO.'),
      );
      if (recItem.quantity <= 0) continue;
      if (recItem.quantity > poItem.remainingToReceive + 0.0001) {
        throw ArgumentError(
          'Cannot receive ${recItem.quantity} for "${poItem.name}" (only ${poItem.remainingToReceive} remaining).',
        );
      }
      if (recItem.batchTracking &&
          (recItem.batchId == null || recItem.batchId!.isEmpty) &&
          (recItem.batchNumber == null || recItem.batchNumber!.trim().isEmpty)) {
        throw ArgumentError('Select or create a batch for "${poItem.name}".');
      }
      if (recItem.serialTracking && recItem.serialNumbers.length != recItem.quantity.round()) {
        throw ArgumentError(
          'Enter exact ${recItem.quantity.round()} serial numbers for "${poItem.name}".',
        );
      }
      if (recItem.mrp != null && recItem.mrp! > 0 && recItem.sellingPrice > recItem.mrp!) {
        throw ArgumentError('Selling price cannot exceed MRP for "${poItem.name}".');
      }
      receivingNow[poItem.id] = recItem.quantity;
    }

    if (receivingNow.isEmpty) {
      throw ArgumentError('Enter received quantity for at least one item.');
    }

    final updatedPoItems = po.items.map((item) {
      final addQty = receivingNow[item.id] ?? 0.0;
      if (addQty <= 0) return item;
      return item.copyWith(receivedQty: item.receivedQty + addQty);
    }).toList();

    final derivedStatus = manualStatusOverride ??
        PurchaseCalculator.derivePoStatus(po.items, receivingNowByItemId: receivingNow);

    final nextPaid = _round2(po.paidAmount + receipt.paidAmount);
    final payStatus = PurchaseCalculator.derivePaymentStatus(
      status: derivedStatus,
      effectiveNetTotal: po.grandTotal,
      paidAmount: nextPaid,
    );

    final grnLog = GrnReceiptLogModel(
      id: receipt.id.isNotEmpty ? receipt.id : _genId('grn'),
      grnNumber: receipt.grnNumber.isNotEmpty
          ? receipt.grnNumber
          : 'GRN-${DateTime.now().year}-${(po.receiptLogs.length + 20).toString().padLeft(3, '0')}',
      poId: po.id,
      receiptDate: receipt.receiptDate,
      warehouse: receipt.warehouse,
      receivedBy: receipt.receivedBy,
      invoiceNo: receipt.invoiceNo,
      notes: receipt.notes,
      items: receipt.items.where((i) => i.quantity > 0).toList(),
      subtotal: receipt.subtotal,
      gstAmount: receipt.gstAmount,
      grandTotal: receipt.grandTotal,
      paymentMethod: receipt.paymentMethod,
      paidAmount: receipt.paidAmount,
    );

    final updatedPo = po.copyWith(
      status: derivedStatus,
      paymentStatus: payStatus,
      paidAmount: nextPaid,
      invoiceNo: (receipt.invoiceNo != null && receipt.invoiceNo!.isNotEmpty)
          ? receipt.invoiceNo!
          : po.invoiceNo,
      warehouse: receipt.warehouse,
      items: updatedPoItems,
      receiptLogs: [grnLog, ...po.receiptLogs],
      updatedAt: DateTime.now(),
    );
    _purchases[idx] = updatedPo;

    // Update stock, supplier balance, and ledger for this receipt
    final supplierRepo = _ref.read(supplierRepositoryProvider);
    final receiptOutstanding = _round2(max(0.0, grnLog.grandTotal - grnLog.paidAmount));
    await supplierRepo.applyPurchaseBalanceDelta(
      supplierId: po.supplierId,
      outstandingDelta: receiptOutstanding,
      purchasesCountDelta: po.receiptLogs.isEmpty ? 1 : 0,
      purchasedAmountDelta: grnLog.grandTotal,
      paidAmountDelta: grnLog.paidAmount,
    );

    await supplierRepo.appendLedgerEntry(
      SupplierLedgerEntry(
        id: _genId('sled'),
        supplierId: po.supplierId,
        purchaseId: po.id,
        referenceNo: grnLog.grnNumber,
        type: SupplierLedgerEntryType.poReceipt,
        amount: grnLog.grandTotal,
        notes: 'GRN ${grnLog.grnNumber} against ${po.poReference ?? po.uiId}',
        timestamp: receipt.receiptDate,
      ),
    );

    if (grnLog.paidAmount > 0) {
      await supplierRepo.appendLedgerEntry(
        SupplierLedgerEntry(
          id: _genId('sled'),
          supplierId: po.supplierId,
          purchaseId: po.id,
          referenceNo: 'PAY-${grnLog.grnNumber}',
          type: SupplierLedgerEntryType.payment,
          amount: grnLog.paidAmount,
          paymentMethod: grnLog.paymentMethod.apiValue,
          notes: 'Payment during GRN receipt ${grnLog.grnNumber}',
          timestamp: receipt.receiptDate.add(const Duration(seconds: 1)),
        ),
      );
    }

    await _syncInventoryAndProducts(
      items: grnLog.items,
      sign: 1,
      referenceNo: grnLog.grnNumber,
      supplierName: po.supplierName,
      purchaseDate: grnLog.receiptDate,
      movementType: MovementType.poPurchase,
      destinationLocation: grnLog.warehouse,
      notes: 'Goods received against ${po.poReference ?? po.uiId}',
    );

    return updatedPo;
  }

  @override
  Future<PurchaseModel> recordPayment({
    required String supplierId,
    required String purchaseId,
    required double amount,
    required PurchasePaymentMethod method,
    String? referenceNo,
    String? notes,
  }) async {
    await Future.delayed(const Duration(milliseconds: 160));
    if (amount <= 0) {
      throw ArgumentError('Payment amount must be greater than 0.');
    }
    final idx = _purchases.indexWhere((p) => p.id == purchaseId);
    if (idx == -1) throw StateError('Purchase not found');
    final purchase = _purchases[idx];

    if (purchase.supplierId != supplierId) {
      throw ArgumentError('Purchase does not belong to the selected supplier.');
    }
    final due = purchase.effectiveOutstanding;
    if (amount > due + 0.01) {
      throw ArgumentError(
        'Payment of ₹${amount.toStringAsFixed(2)} exceeds remaining due ₹${due.toStringAsFixed(2)}.',
      );
    }

    final cleanPay = _round2(min(amount, due));
    final nextPaid = _round2(purchase.paidAmount + cleanPay);
    final nextPayStatus = PurchaseCalculator.derivePaymentStatus(
      status: purchase.status,
      effectiveNetTotal: purchase.effectiveNetTotal,
      paidAmount: nextPaid,
    );

    final updated = purchase.copyWith(
      paidAmount: nextPaid,
      paymentStatus: nextPayStatus,
      paymentMethod: method,
      paymentReferenceNo: referenceNo ?? purchase.paymentReferenceNo,
      updatedAt: DateTime.now(),
    );
    _purchases[idx] = updated;

    final supplierRepo = _ref.read(supplierRepositoryProvider);
    await supplierRepo.applyPurchaseBalanceDelta(
      supplierId: supplierId,
      outstandingDelta: -cleanPay,
      paidAmountDelta: cleanPay,
    );

    await supplierRepo.appendLedgerEntry(
      SupplierLedgerEntry(
        id: _genId('sled'),
        supplierId: supplierId,
        purchaseId: purchaseId,
        referenceNo: 'PAY-${DateTime.now().millisecondsSinceEpoch % 100000}',
        type: SupplierLedgerEntryType.payment,
        amount: cleanPay,
        paymentMethod: method.apiValue,
        transactionRef: referenceNo,
        notes: (notes != null && notes.trim().isNotEmpty)
            ? notes.trim()
            : 'Payment for ${purchase.invoiceNo.isNotEmpty ? purchase.invoiceNo : purchase.uiId}',
        timestamp: DateTime.now(),
      ),
    );

    return updated;
  }

  @override
  Future<PurchaseReturnModel> createPurchaseReturn({
    required String purchaseId,
    required List<PurchaseReturnItemModel> items,
    required String reason,
    String? notes,
    PurchasePaymentMethod? refundMethod,
  }) async {
    await Future.delayed(const Duration(milliseconds: 220));
    final idx = _purchases.indexWhere((p) => p.id == purchaseId);
    if (idx == -1) throw StateError('Purchase not found');
    final purchase = _purchases[idx];

    if (!purchase.canReturn) {
      throw StateError('Returns cannot be recorded for cancelled or draft purchases.');
    }

    final nonZeroItems = items.where((i) => i.returnedQty > 0).toList();
    if (nonZeroItems.isEmpty) {
      throw ArgumentError('Select at least one item to return.');
    }

    final productRepo = _ref.read(productRepositoryProvider);
    for (final retItem in nonZeroItems) {
      final origItem = purchase.items.firstWhere(
        (i) => i.id == retItem.purchaseItemId,
        orElse: () => throw ArgumentError('Original line item not found.'),
      );
      final prod = await productRepo.getProductById(retItem.productId);
      final currentStock = prod?.effectiveStock ?? origItem.quantity;
      final maxReturnable = max(0.0, min(origItem.quantity, currentStock) - origItem.returnedQty);
      if (retItem.returnedQty > maxReturnable + 0.0001) {
        throw ArgumentError(
          'Cannot return ${retItem.returnedQty} for "${retItem.productName}" (max returnable: $maxReturnable).',
        );
      }
    }

    final totalBase = _round2(nonZeroItems.fold(0.0, (s, i) => s + i.baseAmount));
    final totalGst = _round2(nonZeroItems.fold(0.0, (s, i) => s + i.gstAmount));
    final returnValue = _round2(nonZeroItems.fold(0.0, (s, i) => s + i.lineReturnTotal));
    final settlement = PurchaseCalculator.calculateReturnSettlement(
      returnValue: returnValue,
      purchaseOutstanding: purchase.effectiveOutstanding,
    );

    if (settlement.cashRefund > 0 && (refundMethod == null || refundMethod == PurchasePaymentMethod.none)) {
      throw ArgumentError('Please select a refund method for the ₹${settlement.cashRefund.toStringAsFixed(2)} refund.');
    }

    final retModel = PurchaseReturnModel(
      id: _genId('pret'),
      uiId: 'PRET-${DateTime.now().year}-${(purchase.returns.length + 15).toString().padLeft(3, '0')}',
      purchaseId: purchase.id,
      supplierId: purchase.supplierId,
      reason: reason.trim().isEmpty ? 'Other' : reason.trim(),
      notes: notes?.trim(),
      items: nonZeroItems,
      baseAmount: totalBase,
      gstAmount: totalGst,
      returnValue: returnValue,
      adjustedAgainstOutstanding: settlement.adjustedAgainstOutstanding,
      cashRefund: settlement.cashRefund,
      refundMethod: settlement.cashRefund > 0 ? refundMethod : null,
      createdAt: DateTime.now(),
    );

    final updatedItems = purchase.items.map((orig) {
      final matched = nonZeroItems.where((r) => r.purchaseItemId == orig.id);
      if (matched.isEmpty) return orig;
      final qtyAdded = matched.fold(0.0, (s, m) => s + m.returnedQty);
      return orig.copyWith(returnedQty: orig.returnedQty + qtyAdded);
    }).toList();

    final nextTotalReturn = _round2(purchase.totalReturnAmount + returnValue);
    final nextNetTotal = _round2(max(0.0, purchase.grandTotal - nextTotalReturn));
    final nextPayStatus = PurchaseCalculator.derivePaymentStatus(
      status: purchase.status,
      effectiveNetTotal: nextNetTotal,
      paidAmount: purchase.paidAmount,
    );

    _purchases[idx] = purchase.copyWith(
      items: updatedItems,
      returns: [retModel, ...purchase.returns],
      totalReturnAmount: nextTotalReturn,
      paymentStatus: nextPayStatus,
      updatedAt: DateTime.now(),
    );

    final supplierRepo = _ref.read(supplierRepositoryProvider);
    if (settlement.adjustedAgainstOutstanding > 0) {
      await supplierRepo.applyPurchaseBalanceDelta(
        supplierId: purchase.supplierId,
        outstandingDelta: -settlement.adjustedAgainstOutstanding,
      );
    }

    await supplierRepo.appendLedgerEntry(
      SupplierLedgerEntry(
        id: _genId('sled'),
        supplierId: purchase.supplierId,
        purchaseId: purchase.id,
        referenceNo: retModel.uiId,
        type: settlement.cashRefund > 0 && settlement.adjustedAgainstOutstanding <= 0
            ? SupplierLedgerEntryType.purchaseReturnRefund
            : SupplierLedgerEntryType.purchaseReturnAdjusted,
        amount: returnValue,
        adjustedAmount: settlement.adjustedAgainstOutstanding,
        cashRefundAmount: settlement.cashRefund,
        paymentMethod: refundMethod?.apiValue,
        notes: 'Purchase Return (${retModel.reason})'
            '${settlement.cashRefund > 0 ? ' · Refund amount: ${settlement.cashRefund.toStringAsFixed(2)}' : ''}',
        timestamp: retModel.createdAt,
      ),
    );

    final returnStockLines = nonZeroItems
        .map(
          (r) => PurchaseItemModel(
            id: r.purchaseItemId,
            productId: r.productId,
            variantId: r.variantId,
            name: r.productName,
            variantName: r.variantName,
            unit: r.unit,
            quantity: r.returnedQty,
            buyPrice: r.unitBuyPrice,
            gstRate: r.gstRate,
          ),
        )
        .toList();

    await _syncInventoryAndProducts(
      items: returnStockLines,
      sign: -1,
      referenceNo: retModel.uiId,
      supplierName: purchase.supplierName,
      purchaseDate: retModel.createdAt,
      movementType: MovementType.purchaseCancel,
      notes: 'Purchase Return (${retModel.reason}) from ${purchase.uiId}',
    );

    return retModel;
  }

  Future<void> _syncInventoryAndProducts({
    required List<PurchaseItemModel> items,
    required int sign,
    required String referenceNo,
    required String supplierName,
    required DateTime purchaseDate,
    required MovementType movementType,
    String destinationLocation = 'Main Warehouse',
    String? notes,
  }) async {
    final productRepo = _ref.read(productRepositoryProvider);
    final inventoryRepo = _ref.read(inventoryRepositoryProvider);

    for (final item in items) {
      final delta = item.quantity * sign;

      // 1. Update Product repository
      final prod = await productRepo.getProductById(item.productId);
      if (prod != null) {
        final nextCurrentStock = max(0.0, prod.currentStock + delta);

        List<ProductVariantModel> updatedVariants = prod.variants;
        if (item.variantId != null && prod.hasVariants) {
          updatedVariants = prod.variants.map((v) {
            if (v.id == item.variantId) {
              return v.copyWith(
                stock: max(0.0, v.stock + delta),
                costPrice: sign > 0 && item.buyPrice > 0 ? item.buyPrice : v.costPrice,
                sellingPrice: sign > 0 && item.sellingPrice > 0 ? item.sellingPrice : v.sellingPrice,
                mrp: sign > 0 && item.mrp != null && item.mrp! > 0 ? item.mrp : v.mrp,
              );
            }
            return v;
          }).toList();
        }

        List<ProductBatchModel> updatedBatches = List.from(prod.batches);
        if (prod.batchTracking &&
            (item.batchId != null || (item.batchNumber != null && item.batchNumber!.isNotEmpty))) {
          final bIdx = updatedBatches.indexWhere((b) =>
              (item.batchId != null && b.id == item.batchId) ||
              (item.batchNumber != null && b.batchNumber.toLowerCase() == item.batchNumber!.toLowerCase()));
          if (bIdx != -1) {
            final existingBatch = updatedBatches[bIdx];
            updatedBatches[bIdx] = existingBatch.copyWith(
              currentQty: max(0.0, existingBatch.currentQty + delta),
              costPrice: sign > 0 && item.buyPrice > 0 ? item.buyPrice : existingBatch.costPrice,
            );
          } else if (sign > 0 && item.batchNumber != null && item.batchNumber!.isNotEmpty) {
            updatedBatches.add(
              ProductBatchModel(
                id: item.batchId ?? _genId('batch'),
                batchNumber: item.batchNumber!,
                mfgDate: item.mfgDate ?? DateTime.now(),
                expDate: item.expDate ?? DateTime.now().add(const Duration(days: 180)),
                initialQty: item.quantity,
                currentQty: item.quantity,
                costPrice: item.buyPrice,
              ),
            );
          }
        }

        List<ProductSerialModel> updatedSerials = List.from(prod.serials);
        if (item.serialNumbers.isNotEmpty) {
          if (sign > 0) {
            for (final sn in item.serialNumbers) {
              if (!updatedSerials.any((s) => s.serialNumber == sn)) {
                updatedSerials.add(
                  ProductSerialModel(
                    id: _genId('ser'),
                    variantId: item.variantId,
                    serialNumber: sn,
                    createdAt: DateTime.now(),
                  ),
                );
              }
            }
          } else {
            updatedSerials.removeWhere((s) => item.serialNumbers.contains(s.serialNumber));
          }
        }

        final updatedProduct = prod.copyWith(
          currentStock: nextCurrentStock,
          variants: updatedVariants,
          batches: updatedBatches,
          serials: updatedSerials,
          costPrice: sign > 0 && item.buyPrice > 0 ? item.buyPrice : prod.costPrice,
          sellingPrice: sign > 0 && item.sellingPrice > 0 ? item.sellingPrice : prod.sellingPrice,
          mrp: sign > 0 && item.mrp != null && item.mrp! > 0 ? item.mrp : prod.mrp,
          stockMovements: [
            StockMovementModel(
              id: _genId('pmov'),
              type: sign > 0 ? 'purchase' : 'return',
              quantity: delta,
              referenceNo: referenceNo,
              timestamp: purchaseDate,
              note: notes ?? '$supplierName ($referenceNo)',
            ),
            ...prod.stockMovements,
          ],
          purchaseHistory: sign > 0
              ? [
                  PurchaseHistoryItem(
                    id: _genId('ph'),
                    poNumber: referenceNo,
                    vendorName: supplierName,
                    date: purchaseDate,
                    unitPrice: item.buyPrice,
                    allocatedCharges: item.allocatedCharge,
                    landedCost: item.landedCostPerUnit > 0 ? item.landedCostPerUnit : item.buyPrice,
                    qty: item.quantity,
                  ),
                  ...prod.purchaseHistory,
                ]
              : prod.purchaseHistory,
        );

        await productRepo.updateProduct(updatedProduct);
      }

      // 2. Update Inventory repository & Stock Movement ledger
      await inventoryRepo.recordPurchaseStockMovement(
        productId: item.productId,
        productName: item.name,
        variantId: item.variantId,
        variantName: item.variantName,
        batchId: item.batchId,
        batchNumber: item.batchNumber,
        mfgDate: item.mfgDate,
        expDate: item.expDate,
        serialNumbers: item.serialNumbers,
        signedQuantity: delta,
        referenceNo: referenceNo,
        movementType: movementType,
        destinationLocation: sign > 0 ? (item.storageLocation ?? destinationLocation) : supplierName,
        sourceLocation: sign > 0 ? supplierName : destinationLocation,
        notes: notes,
        costPrice: sign > 0 && item.buyPrice > 0 ? item.buyPrice : null,
        sellPrice: sign > 0 && item.sellingPrice > 0 ? item.sellingPrice : null,
        mrp: sign > 0 && item.mrp != null && item.mrp! > 0 ? item.mrp : null,
      );
    }
  }

  @override
  Future<List<CustomFieldDefinition>> getPurchaseCustomFields() async {
    return List.unmodifiable(_customFields);
  }

  @override
  Future<CustomFieldDefinition> upsertPurchaseCustomField(CustomFieldDefinition field) async {
    final idx = _customFields.indexWhere((f) => f.id == field.id);
    if (idx >= 0) {
      if (_customFields[idx].hasValues && _customFields[idx].type != field.type) {
        throw StateError('Cannot change field type once purchases use this field.');
      }
      _customFields[idx] = field.copyWith(hasValues: _customFields[idx].hasValues);
      return _customFields[idx];
    }
    final created = field.copyWith(id: _genId('pur-cf'), hasValues: false);
    _customFields.add(created);
    return created;
  }

  @override
  Future<void> deletePurchaseCustomField(String fieldId) async {
    final idx = _customFields.indexWhere((f) => f.id == fieldId);
    if (idx == -1) return;
    if (_customFields[idx].hasValues) {
      throw StateError('Cannot delete custom field with saved purchase values.');
    }
    _customFields.removeAt(idx);
  }

  @override
  Future<List<PurchaseLocalDraft>> getLocalDrafts() async => List.unmodifiable(_localDrafts);

  @override
  Future<PurchaseLocalDraft> saveLocalDraft(PurchaseLocalDraft draft) async {
    final idx = _localDrafts.indexWhere((d) => d.id == draft.id);
    if (idx >= 0) {
      _localDrafts[idx] = draft;
    } else {
      _localDrafts.insert(0, draft);
    }
    return draft;
  }

  @override
  Future<void> deleteLocalDraft(String draftId) async {
    _localDrafts.removeWhere((d) => d.id == draftId);
  }
}

final mockPurchaseRepositoryProvider = Provider<MockPurchaseRepository>((ref) {
  return MockPurchaseRepository(ref);
});

final purchaseRepositoryProvider = Provider<IPurchaseRepository>((ref) {
  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.mock) {
    return ref.watch(mockPurchaseRepositoryProvider);
  }
  return ApiPurchaseRepository(
    apiClient: ref.watch(apiClientProvider),
    shopIdGetter: () => ref.read(activeShopIdProvider),
  );
});
