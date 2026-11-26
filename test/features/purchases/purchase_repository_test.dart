import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/customers/data/models/custom_field.dart';
import 'package:mobile_app/features/inventory/data/models/stock_movement_model.dart';
import 'package:mobile_app/features/inventory/data/repositories/inventory_repository.dart';
import 'package:mobile_app/features/products/data/repositories/product_repository.dart';
import 'package:mobile_app/features/purchases/data/models/purchase_model.dart';
import 'package:mobile_app/features/purchases/data/repositories/purchase_repository.dart';
import 'package:mobile_app/features/suppliers/data/models/supplier_model.dart';
import 'package:mobile_app/features/suppliers/data/repositories/supplier_repository.dart';

void main() {
  late ProviderContainer container;
  late IPurchaseRepository purchaseRepo;
  late ISupplierRepository supplierRepo;
  late IProductRepository productRepo;
  late IInventoryRepository inventoryRepo;

  setUp(() {
    container = ProviderContainer();
    purchaseRepo = container.read(purchaseRepositoryProvider);
    supplierRepo = container.read(supplierRepositoryProvider);
    productRepo = container.read(productRepositoryProvider);
    inventoryRepo = container.read(inventoryRepositoryProvider);
  });

  tearDown(() => container.dispose());

  test('Supplier normalization, contact person rule, delete guard & custom field lock', () async {
    final created = await supplierRepo.createSupplier(
      SupplierModel(
        id: '',
        name: '  Test Vendor  ',
        phone: '9988776655',
        email: '   ',
        gstNumber: '29aabct1234a1z1',
        contactPerson: SupplierContactPerson(name: '   ', email: 'ignored@test.com'),
      ),
    );

    expect(created.name, 'Test Vendor');
    expect(created.email, isNull);
    expect(created.gstNumber, '29AABCT1234A1Z1');
    expect(created.contactPerson, isNull);

    // Manual increment blocks delete until cleared
    await supplierRepo.updateOutstanding(
      supplierId: created.id,
      mode: 'INCREMENT',
      amount: 500.0,
      notes: 'Opening balance',
    );
    await expectLater(supplierRepo.deleteSupplier(created.id), throwsStateError);

    await supplierRepo.updateOutstanding(
      supplierId: created.id,
      mode: 'DIRECT',
      amount: 0.0,
      notes: 'Cleared',
    );
    await supplierRepo.deleteSupplier(created.id);
    expect(await supplierRepo.getSupplierById(created.id), isNull);

    // Custom field lock check (sup-cf-1 hasValues == true)
    await expectLater(supplierRepo.deleteCustomFieldDefinition('sup-cf-1'), throwsStateError);
    await expectLater(
      supplierRepo.upsertCustomFieldDefinition(
        const CustomFieldDefinition(
          id: 'sup-cf-1',
          fieldName: 'credit_period_days',
          labelName: 'Credit Period (Days)',
          type: CustomFieldType.text,
        ),
      ),
      throwsStateError,
    );
  });

  test('Direct purchase updates product stock, stock movements, and supplier payables', () async {
    final beforeProd = (await productRepo.getProductById('prod-001'))!;
    final beforeSup = (await supplierRepo.getSupplierById('sup-003'))!;

    final created = await purchaseRepo.createDirectPurchase(
      PurchaseModel(
        id: '',
        type: PurchaseRecordType.direct,
        status: PurchaseStatus.completed,
        supplierId: beforeSup.id,
        supplierName: beforeSup.name,
        invoiceNo: 'INV-TEST-101',
        purchaseDate: DateTime.now(),
        subtotal: 1300.0,
        totalGst: 65.0,
        grandTotal: 1365.0,
        paidAmount: 365.0,
        paymentMethod: PurchasePaymentMethod.upi,
        items: const [
          PurchaseItemModel(
            id: 'line-1',
            productId: 'prod-001',
            name: 'Tata Sampann Organic Turmeric Powder',
            unit: 'Packet (500g)',
            quantity: 10,
            buyPrice: 136.50,
            sellingPrice: 185.0,
            mrp: 210.0,
            gstRate: 5.0,
          ),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );

    final afterProd = (await productRepo.getProductById('prod-001'))!;
    final afterSup = (await supplierRepo.getSupplierById('sup-003'))!;
    final movements = await inventoryRepo.getStockMovements();

    expect(afterProd.currentStock, beforeProd.currentStock + 10);
    expect(afterSup.outstanding, beforeSup.outstanding + 1000.0);
    expect(
      movements.any((m) => m.reference == created.uiId && m.type == MovementType.purchase && m.quantity == 10),
      isTrue,
    );

    // Overpayment prevented
    await expectLater(
      purchaseRepo.recordPayment(
        supplierId: beforeSup.id,
        purchaseId: created.id,
        amount: 1500.0,
        method: PurchasePaymentMethod.cash,
      ),
      throwsArgumentError,
    );

    // Valid partial payment updates outstanding
    await purchaseRepo.recordPayment(
      supplierId: beforeSup.id,
      purchaseId: created.id,
      amount: 1000.0,
      method: PurchasePaymentMethod.cash,
    );
    final settledPo = (await purchaseRepo.getPurchaseById(created.id))!;
    expect(settledPo.effectiveOutstanding, 0.0);
    expect(settledPo.paymentStatus, PurchasePaymentStatus.paid);
  });

  test('Purchase with returns cannot be edited; cancel reverses stock', () async {
    final withReturn = (await purchaseRepo.getPurchaseById('pur-003'))!;
    expect(withReturn.canEdit, isFalse);
    await expectLater(purchaseRepo.updateDirectPurchase(withReturn), throwsStateError);

    final beforeProd = (await productRepo.getProductById('prod-001'))!;
    final created = await purchaseRepo.createDirectPurchase(
      PurchaseModel(
        id: '',
        type: PurchaseRecordType.direct,
        status: PurchaseStatus.completed,
        supplierId: 'sup-003',
        supplierName: 'Sri Krishna Agro Traders',
        invoiceNo: 'INV-CAN-01',
        purchaseDate: DateTime.now(),
        subtotal: 1300.0,
        totalGst: 65.0,
        grandTotal: 1365.0,
        items: const [
          PurchaseItemModel(
            id: 'line-can',
            productId: 'prod-001',
            name: 'Tata Sampann Organic Turmeric Powder',
            unit: 'Packet (500g)',
            quantity: 10,
            buyPrice: 136.50,
            sellingPrice: 185.0,
            mrp: 210.0,
            gstRate: 5.0,
          ),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );
    expect((await productRepo.getProductById('prod-001'))!.currentStock, beforeProd.currentStock + 10);

    await purchaseRepo.cancelPurchase(created.id);
    final cancelled = (await purchaseRepo.getPurchaseById(created.id))!;
    final afterProd = (await productRepo.getProductById('prod-001'))!;
    final movements = await inventoryRepo.getStockMovements();

    expect(cancelled.status, PurchaseStatus.cancelled);
    expect(afterProd.currentStock, beforeProd.currentStock);
    expect(
      movements.any((m) => m.reference == created.uiId && m.type == MovementType.purchaseCancel && m.quantity == -10),
      isTrue,
    );
  });

  test('PO partial & final GRN receipt updates PO status and inventory stock', () async {
    final po = (await purchaseRepo.getPurchaseById('po-002'))!;
    expect(po.status, PurchaseStatus.partial);

    // Over-receipt blocked (item po-item-4 has 10 remaining)
    await expectLater(
      purchaseRepo.receiveGoodsReceipt(
        poId: po.id,
        receipt: GrnReceiptLogModel(
          id: '',
          grnNumber: '',
          poId: po.id,
          receiptDate: DateTime.now(),
          warehouse: 'Main Warehouse',
          items: [
            po.items[1].copyWith(quantity: 12),
          ],
          subtotal: 10200,
          gstAmount: 1224,
          grandTotal: 11424,
        ),
      ),
      throwsArgumentError,
    );

    // Valid receipt completes all remaining items
    final completed = await purchaseRepo.receiveGoodsReceipt(
      poId: po.id,
      receipt: GrnReceiptLogModel(
        id: '',
        grnNumber: '',
        poId: po.id,
        receiptDate: DateTime.now(),
        warehouse: 'Main Warehouse',
        items: [
          po.items[0].copyWith(quantity: 5), // remaining 5
          po.items[1].copyWith(quantity: 10), // remaining 10
        ],
        subtotal: 12750,
        gstAmount: 1530,
        grandTotal: 14280,
        paymentMethod: PurchasePaymentMethod.bank,
        paidAmount: 14280,
      ),
    );

    expect(completed.status, PurchaseStatus.completed);
    expect(completed.totalRemainingQty, 0.0);
    final movements = await inventoryRepo.getStockMovements();
    expect(movements.any((m) => m.type == MovementType.poPurchase), isTrue);
  });
}
