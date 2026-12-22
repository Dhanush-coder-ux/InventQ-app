import '../models/product_model.dart';
import 'dart:typed_data';
import '../../../../core/utils/spreadsheet_codec.dart';
import '../models/product_filter.dart';
import 'product_repository.dart';

class MockProductRepository implements IProductRepository {
  final List<ProductModel> _products = [
    ProductModel(
      id: 'prod-001',
      name: 'Tata Sampann Organic Turmeric Powder',
      brand: 'Tata Sampann',
      categoryId: 'cat-grocery',
      categoryName: 'Groceries',
      unitId: 'unit-pkt',
      unitName: 'Packet (500g)',
      description: 'High curcumin organic turmeric powder with natural oils preserved.',
      barcode: '8901030891234',
      sku: 'TAT-TURM-500',
      hsnCode: '091030',
      mrp: 210.0,
      sellingPrice: 185.0,
      costPrice: 130.0,
      buyPriceTaxInclusive: false,
      gstRate: 5.0,
      discountPercent: 0.0,
      discountAmount: 0.0,
      trackStock: true,
      openingStock: 60.0,
      currentStock: 48.0,
      reorderPoint: 15.0,
      maxStock: 100.0,
      location: 'Aisle 2 - Shelf B3',
      visibleOnline: true,
      hasVariants: false,
      batchTracking: false,
      serialTracking: false,
      stockMovements: [
        StockMovementModel(
          id: 'mov-001',
          type: 'purchase',
          quantity: 60,
          referenceNo: 'PO-2024-0012',
          timestamp: DateTime.now().subtract(const Duration(days: 14)),
          note: 'Initial batch inward from Tata Consumer Ltd.',
        ),
        StockMovementModel(
          id: 'mov-002',
          type: 'sale',
          quantity: -12,
          referenceNo: 'INV-2024-8841',
          timestamp: DateTime.now().subtract(const Duration(days: 2)),
          note: 'POS retail checkout bill #8841',
        ),
      ],
      purchaseHistory: [
        PurchaseHistoryItem(
          id: 'ph-001',
          poNumber: 'PO-2024-0012',
          vendorName: 'Tata Consumer Products Ltd.',
          date: DateTime.now().subtract(const Duration(days: 14)),
          unitPrice: 130.0,
          allocatedCharges: 4.5,
          landedCost: 134.5,
          qty: 60.0,
        ),
      ],
      createdAt: DateTime.now().subtract(const Duration(days: 30)),
      updatedAt: DateTime.now().subtract(const Duration(days: 2)),
    ),
    ProductModel(
      id: 'prod-002',
      name: 'Nike Dri-FIT Running T-Shirt',
      brand: 'Nike',
      categoryId: 'cat-clothing',
      categoryName: 'Apparel',
      unitId: 'unit-pcs',
      unitName: 'Pieces',
      description: 'Moisture-wicking athletic performance crewneck t-shirt.',
      barcode: '886549123891',
      sku: 'NKE-DF-TEE',
      hsnCode: '610910',
      mrp: 1899.0,
      sellingPrice: 1499.0,
      costPrice: 850.0,
      buyPriceTaxInclusive: false,
      gstRate: 12.0,
      discountPercent: 5.0,
      discountAmount: 74.95,
      trackStock: true,
      openingStock: 35.0,
      currentStock: 28.0,
      reorderPoint: 8.0,
      maxStock: 60.0,
      location: 'Section C - Rack 12',
      visibleOnline: true,
      hasVariants: true,
      batchTracking: false,
      serialTracking: false,
      variants: [
        ProductVariantModel(
          id: 'var-001',
          sku: 'NKE-DF-TEE-BLK-M',
          barcode: '886549123891-1',
          attributes: {'Color': 'Black', 'Size': 'M'},
          sellingPrice: 1499.0,
          costPrice: 850.0,
          mrp: 1899.0,
          stock: 10.0,
          reorderPoint: 3.0,
          isActive: true,
        ),
        ProductVariantModel(
          id: 'var-002',
          sku: 'NKE-DF-TEE-BLK-L',
          barcode: '886549123891-2',
          attributes: {'Color': 'Black', 'Size': 'L'},
          sellingPrice: 1499.0,
          costPrice: 850.0,
          mrp: 1899.0,
          stock: 8.0,
          reorderPoint: 2.0,
          isActive: true,
        ),
        ProductVariantModel(
          id: 'var-003',
          sku: 'NKE-DF-TEE-NVY-M',
          barcode: '886549123891-3',
          attributes: {'Color': 'Navy', 'Size': 'M'},
          sellingPrice: 1499.0,
          costPrice: 850.0,
          mrp: 1899.0,
          stock: 6.0,
          reorderPoint: 2.0,
          isActive: true,
        ),
        ProductVariantModel(
          id: 'var-004',
          sku: 'NKE-DF-TEE-NVY-L',
          barcode: '886549123891-4',
          attributes: {'Color': 'Navy', 'Size': 'L'},
          sellingPrice: 1499.0,
          costPrice: 850.0,
          mrp: 1899.0,
          stock: 4.0,
          reorderPoint: 2.0,
          isActive: true,
        ),
      ],
      stockMovements: [
        StockMovementModel(
          id: 'mov-003',
          type: 'purchase',
          quantity: 35,
          referenceNo: 'PO-2024-0018',
          timestamp: DateTime.now().subtract(const Duration(days: 10)),
          note: 'Direct consignment from Nike India Pvt Ltd.',
        ),
      ],
      purchaseHistory: [
        PurchaseHistoryItem(
          id: 'ph-002',
          poNumber: 'PO-2024-0018',
          vendorName: 'Nike India Pvt Ltd',
          date: DateTime.now().subtract(const Duration(days: 10)),
          unitPrice: 850.0,
          allocatedCharges: 25.0,
          landedCost: 875.0,
          qty: 35.0,
        ),
      ],
      createdAt: DateTime.now().subtract(const Duration(days: 20)),
      updatedAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
    ProductModel(
      id: 'prod-003',
      name: 'Amul Pasteurised Butter 500g',
      brand: 'Amul',
      categoryId: 'cat-dairy',
      categoryName: 'Dairy & Cold',
      unitId: 'unit-pkt',
      unitName: 'Brick (500g)',
      description: 'Delicious cream butter made from fresh pure cow & buffalo milk.',
      barcode: '8901262010152',
      sku: 'AMUL-BTR-500',
      hsnCode: '040510',
      mrp: 285.0,
      sellingPrice: 275.0,
      costPrice: 242.0,
      buyPriceTaxInclusive: false,
      gstRate: 12.0,
      trackStock: true,
      openingStock: 50.0,
      currentStock: 32.0,
      reorderPoint: 12.0,
      maxStock: 80.0,
      location: 'Chiller Display - Bin 1',
      visibleOnline: true,
      hasVariants: false,
      batchTracking: true,
      serialTracking: false,
      batches: [
        ProductBatchModel(
          id: 'bat-001',
          batchNumber: 'BT-2024-09B',
          mfgDate: DateTime.now().subtract(const Duration(days: 20)),
          expDate: DateTime.now().add(const Duration(days: 160)),
          initialQty: 30.0,
          currentQty: 22.0,
          costPrice: 242.0,
        ),
        ProductBatchModel(
          id: 'bat-002',
          batchNumber: 'BT-2024-08A',
          mfgDate: DateTime.now().subtract(const Duration(days: 150)),
          expDate: DateTime.now().add(const Duration(days: 15)), // Near expiry!
          initialQty: 20.0,
          currentQty: 10.0,
          costPrice: 238.0,
        ),
      ],
      stockMovements: [
        StockMovementModel(
          id: 'mov-004',
          type: 'purchase',
          quantity: 50,
          referenceNo: 'PO-2024-0022',
          timestamp: DateTime.now().subtract(const Duration(days: 8)),
          note: 'Refrigerated delivery from Gujarat Milk Co-op',
        ),
      ],
      purchaseHistory: [
        PurchaseHistoryItem(
          id: 'ph-003',
          poNumber: 'PO-2024-0022',
          vendorName: 'Gujarat Co-operative Milk Marketing Federation',
          date: DateTime.now().subtract(const Duration(days: 8)),
          unitPrice: 242.0,
          allocatedCharges: 6.0,
          landedCost: 248.0,
          qty: 50.0,
        ),
      ],
      createdAt: DateTime.now().subtract(const Duration(days: 15)),
      updatedAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
    ProductModel(
      id: 'prod-004',
      name: 'OnePlus Nord CE 3 5G (128GB)',
      brand: 'OnePlus',
      categoryId: 'cat-electronics',
      categoryName: 'Electronics',
      unitId: 'unit-box',
      unitName: 'Box',
      description: 'Snapdragon 782G, 80W SUPERVOOC charging, 50MP Sony IMX890 OIS camera.',
      barcode: '6921815624103',
      sku: 'OP-NORD-CE3-128',
      hsnCode: '851713',
      mrp: 24999.0,
      sellingPrice: 21999.0,
      costPrice: 18200.0,
      buyPriceTaxInclusive: false,
      gstRate: 18.0,
      discountPercent: 4.0,
      discountAmount: 879.96,
      trackStock: true,
      openingStock: 5.0,
      currentStock: 4.0,
      reorderPoint: 2.0,
      maxStock: 15.0,
      location: 'Electronics Vault - Shelf 1',
      visibleOnline: true,
      hasVariants: false,
      batchTracking: false,
      serialTracking: true,
      serials: [
        ProductSerialModel(
          id: 'ser-001',
          serialNumber: 'IMEI86419206239101',
          status: SerialStatus.available,
          createdAt: DateTime.now().subtract(const Duration(days: 6)),
        ),
        ProductSerialModel(
          id: 'ser-002',
          serialNumber: 'IMEI86419206239102',
          status: SerialStatus.available,
          createdAt: DateTime.now().subtract(const Duration(days: 6)),
        ),
        ProductSerialModel(
          id: 'ser-003',
          serialNumber: 'IMEI86419206239103',
          status: SerialStatus.available,
          createdAt: DateTime.now().subtract(const Duration(days: 6)),
        ),
        ProductSerialModel(
          id: 'ser-004',
          serialNumber: 'IMEI86419206239104',
          status: SerialStatus.available,
          createdAt: DateTime.now().subtract(const Duration(days: 6)),
        ),
        ProductSerialModel(
          id: 'ser-005',
          serialNumber: 'IMEI86419206239100',
          status: SerialStatus.sold,
          createdAt: DateTime.now().subtract(const Duration(days: 6)),
        ),
      ],
      stockMovements: [
        StockMovementModel(
          id: 'mov-005',
          type: 'purchase',
          quantity: 5,
          referenceNo: 'PO-2024-0029',
          timestamp: DateTime.now().subtract(const Duration(days: 6)),
          note: 'Stock received with registered IMEI list',
        ),
      ],
      purchaseHistory: [
        PurchaseHistoryItem(
          id: 'ph-004',
          poNumber: 'PO-2024-0029',
          vendorName: 'Brightstar Telecommunications India',
          date: DateTime.now().subtract(const Duration(days: 6)),
          unitPrice: 18200.0,
          allocatedCharges: 150.0,
          landedCost: 18350.0,
          qty: 5.0,
        ),
      ],
      createdAt: DateTime.now().subtract(const Duration(days: 12)),
      updatedAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
    ProductModel(
      id: 'prod-005',
      name: 'Sony WH-1000XM5 Wireless Headphones',
      brand: 'Sony',
      categoryId: 'cat-electronics',
      categoryName: 'Electronics',
      unitId: 'unit-box',
      unitName: 'Box',
      description: 'Industry leading noise cancelling headphones with 2 processors and 8 microphones.',
      barcode: '4548736132580',
      sku: 'SNY-WH1000-XM5',
      hsnCode: '851830',
      mrp: 34990.0,
      sellingPrice: 29990.0,
      costPrice: 23500.0,
      buyPriceTaxInclusive: false,
      gstRate: 18.0,
      trackStock: true,
      openingStock: 8.0,
      currentStock: 2.0, // LOW STOCK!
      reorderPoint: 3.0,
      maxStock: 12.0,
      location: 'Electronics Display - Counter A',
      visibleOnline: true,
      hasVariants: false,
      batchTracking: false,
      serialTracking: false,
      stockMovements: [
        StockMovementModel(
          id: 'mov-006',
          type: 'purchase',
          quantity: 8,
          referenceNo: 'PO-2024-0015',
          timestamp: DateTime.now().subtract(const Duration(days: 20)),
          note: 'Sony Authorized Distributor invoice',
        ),
      ],
      purchaseHistory: [
        PurchaseHistoryItem(
          id: 'ph-005',
          poNumber: 'PO-2024-0015',
          vendorName: 'Redington India Ltd',
          date: DateTime.now().subtract(const Duration(days: 20)),
          unitPrice: 23500.0,
          allocatedCharges: 120.0,
          landedCost: 23620.0,
          qty: 8.0,
        ),
      ],
      createdAt: DateTime.now().subtract(const Duration(days: 25)),
      updatedAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
    ProductModel(
      id: 'prod-006',
      name: 'Prestige Iris 750 Watt Mixer Grinder',
      brand: 'Prestige',
      categoryId: 'cat-appliances',
      categoryName: 'Home Appliances',
      unitId: 'unit-box',
      unitName: 'Box',
      description: '3 stainless steel jars + 1 juicer jar with heavy duty copper motor.',
      barcode: '8901365412901',
      sku: 'PRS-IRIS-750',
      hsnCode: '850940',
      mrp: 4199.0,
      sellingPrice: 3299.0,
      costPrice: 2450.0,
      buyPriceTaxInclusive: false,
      gstRate: 18.0,
      trackStock: true,
      openingStock: 10.0,
      currentStock: 0.0, // OUT OF STOCK!
      reorderPoint: 3.0,
      maxStock: 20.0,
      location: 'Home Goods Aisle - Rack 3',
      visibleOnline: true,
      hasVariants: false,
      batchTracking: false,
      serialTracking: false,
      stockMovements: [
        StockMovementModel(
          id: 'mov-007',
          type: 'sale',
          quantity: -10,
          referenceNo: 'INV-2024-7890',
          timestamp: DateTime.now().subtract(const Duration(days: 3)),
          note: 'Stock exhausted via Diwali retail rush',
        ),
      ],
      purchaseHistory: [
        PurchaseHistoryItem(
          id: 'ph-006',
          poNumber: 'PO-2024-0009',
          vendorName: 'TTK Prestige Distribution',
          date: DateTime.now().subtract(const Duration(days: 35)),
          unitPrice: 2450.0,
          allocatedCharges: 40.0,
          landedCost: 2490.0,
          qty: 10.0,
        ),
      ],
      createdAt: DateTime.now().subtract(const Duration(days: 40)),
      updatedAt: DateTime.now().subtract(const Duration(days: 3)),
    ),
    ProductModel(
      id: 'prod-007',
      name: 'Fast Express Doorstep Delivery & Assembly',
      brand: 'inventQ Store',
      categoryId: 'cat-services',
      categoryName: 'Store Services',
      unitId: 'unit-job',
      unitName: 'Service Job',
      description: 'Same day technician delivery and appliance installation assistance.',
      barcode: 'SRV-DLV-001',
      sku: 'SRV-DLV-ASSM',
      hsnCode: '998719',
      mrp: 350.0,
      sellingPrice: 250.0,
      costPrice: 100.0,
      buyPriceTaxInclusive: false,
      gstRate: 18.0,
      trackStock: false, // Made to order / non-stocked
      openingStock: 0.0,
      currentStock: 0.0,
      reorderPoint: 0.0,
      visibleOnline: true,
      hasVariants: false,
      batchTracking: false,
      serialTracking: false,
      createdAt: DateTime.now().subtract(const Duration(days: 50)),
      updatedAt: DateTime.now().subtract(const Duration(days: 10)),
    ),
  ];

  @override
  Future<List<ProductModel>> getProducts({ProductFilter? filter}) async {
    await Future.delayed(const Duration(milliseconds: 150));
    List<ProductModel> list = List.from(_products);

    if (filter != null) {
      if (filter.excludeNonTracking) {
        list = list.where((p) => p.trackStock).toList();
      }
      if (filter.query.isNotEmpty) {
        final q = filter.query.toLowerCase();
        list = list.where((p) {
          final matchName = p.name.toLowerCase().contains(q);
          final matchBrand = p.brand.toLowerCase().contains(q);
          final matchSku = p.sku.toLowerCase().contains(q);
          final matchBarcode = p.barcode.toLowerCase().contains(q);
          final matchCat = p.categoryName.toLowerCase().contains(q);
          return matchName || matchBrand || matchSku || matchBarcode || matchCat;
        }).toList();
      }

      if (filter.categoryId != null && filter.categoryId != 'all') {
        list = list.where((p) => p.categoryId == filter.categoryId).toList();
      }

      if (filter.brand != null && filter.brand!.isNotEmpty) {
        list = list.where((p) => p.brand.toLowerCase() == filter.brand!.toLowerCase()).toList();
      }

      switch (filter.stockStatus) {
        case StockFilterStatus.inStock:
          list = list.where((p) => !p.isOutOfStock && !p.isLowStock).toList();
          break;
        case StockFilterStatus.lowStock:
          list = list.where((p) => p.isLowStock).toList();
          break;
        case StockFilterStatus.outOfStock:
          list = list.where((p) => p.isOutOfStock).toList();
          break;
        case StockFilterStatus.all:
          break;
      }

      switch (filter.trackingType) {
        case TrackingFilterType.simple:
          list = list.where((p) => !p.hasVariants && !p.batchTracking && !p.serialTracking).toList();
          break;
        case TrackingFilterType.variants:
          list = list.where((p) => p.hasVariants).toList();
          break;
        case TrackingFilterType.batch:
          list = list.where((p) => p.batchTracking).toList();
          break;
        case TrackingFilterType.serial:
          list = list.where((p) => p.serialTracking).toList();
          break;
        case TrackingFilterType.all:
          break;
      }

      switch (filter.sortBy) {
        case ProductSortBy.nameAsc:
          list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
          break;
        case ProductSortBy.nameDesc:
          list.sort((a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
          break;
        case ProductSortBy.stockLowHigh:
          list.sort((a, b) => a.effectiveStock.compareTo(b.effectiveStock));
          break;
        case ProductSortBy.stockHighLow:
          list.sort((a, b) => b.effectiveStock.compareTo(a.effectiveStock));
          break;
        case ProductSortBy.priceLowHigh:
          list.sort((a, b) => a.sellingPrice.compareTo(b.sellingPrice));
          break;
        case ProductSortBy.priceHighLow:
          list.sort((a, b) => b.sellingPrice.compareTo(a.sellingPrice));
          break;
        case ProductSortBy.newest:
          list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          break;
      }
    }

    return list;
  }

  @override
  Future<ProductModel?> getProductById(String id) async {
    await Future.delayed(const Duration(milliseconds: 100));
    try {
      return _products.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<ProductModel?> getProductByBarcode(String barcode) async {
    await Future.delayed(const Duration(milliseconds: 100));
    final clean = barcode.trim().toLowerCase();
    for (final p in _products) {
      if (p.barcode.toLowerCase() == clean) return p;
      for (final v in p.variants) {
        if (v.barcode?.toLowerCase() == clean) return p;
      }
    }
    return null;
  }

  @override
  Future<List<String>> getCategories() async {
    return [
      'Groceries',
      'Apparel',
      'Dairy & Cold',
      'Electronics',
      'Home Appliances',
      'Store Services',
      'Personal Care',
    ];
  }

  @override
  Future<List<String>> getBrands() async {
    return [
      'Tata Sampann',
      'Nike',
      'Amul',
      'OnePlus',
      'Sony',
      'Prestige',
      'inventQ Store',
    ];
  }

  @override
  Future<List<String>> getUnits() async {
    return [
      'Pieces',
      'Packet (500g)',
      'Kg',
      'Gram',
      'Litre',
      'MilliLitre',
      'Box',
      'Brick (500g)',
      'Service Job',
    ];
  }

  @override
  Future<ProductModel> createProduct(ProductModel product) async {
    await Future.delayed(const Duration(milliseconds: 200));
    final newId = 'prod-${DateTime.now().millisecondsSinceEpoch}';
    final created = product.copyWith(
      id: newId,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    _products.insert(0, created);
    return created;
  }

  @override
  Future<ProductModel> updateProduct(ProductModel product) async {
    await Future.delayed(const Duration(milliseconds: 200));
    final index = _products.indexWhere((p) => p.id == product.id);
    if (index >= 0) {
      final updated = product.copyWith(updatedAt: DateTime.now());
      _products[index] = updated;
      return updated;
    }
    throw Exception('Product not found for update');
  }

  @override
  Future<bool> deleteProduct(String id) async {
    await Future.delayed(const Duration(milliseconds: 150));
    final before = _products.length;
    _products.removeWhere((p) => p.id == id);
    return _products.length < before;
  }

  @override
  Future<void> bulkDeleteProducts(List<String> ids) async {
    await Future.delayed(const Duration(milliseconds: 150));
    final idSet = ids.toSet();
    _products.removeWhere((p) => idSet.contains(p.id));
  }

  @override
  Future<Uint8List> exportProducts({
    required String format,
    required String scope,
    ProductFilter? filter,
    List<ProductModel>? visibleProducts,
    int startIndex = 0,
    int endIndex = 50,
  }) async {
    List<ProductModel> items;
    if (scope == 'visible' && visibleProducts != null) {
      items = List<ProductModel>.from(visibleProducts);
    } else {
      items = await getProducts(filter: filter);
      if (scope == 'custom' && items.isNotEmpty) {
        final safeStart = startIndex.clamp(0, items.length);
        final safeEnd = endIndex.clamp(safeStart, items.length);
        items = items.sublist(safeStart, safeEnd);
      }
    }

    const headers = [
      'Product ID',
      'Name',
      'Brand',
      'Category',
      'Unit',
      'SKU',
      'Barcode',
      'HSN',
      'MRP',
      'Selling Price',
      'Cost Price',
      'GST %',
      'Current Stock',
      'Reorder Point',
    ];
    final rows = items
        .map(
          (p) => <dynamic>[
            p.id,
            p.name,
            p.brand,
            p.categoryName,
            p.unitName,
            p.sku,
            p.barcode,
            p.hsnCode ?? '',
            p.mrp ?? 0,
            p.sellingPrice,
            p.costPrice,
            p.gstRate,
            p.effectiveStock,
            p.reorderPoint,
          ],
        )
        .toList();

    if (format.toLowerCase() == 'csv') {
      return SpreadsheetCodec.encodeCsv(headers, rows);
    }
    return SpreadsheetCodec.encodeXlsx(headers, rows, sheetName: 'Products');
  }

  @override
  Future<List<Map<String, dynamic>>> getProductNames() async {
    return _products
        .map((p) => {'id': p.id, 'name': p.name, 'sku': p.sku})
        .toList();
  }

  @override
  Future<int> bulkImportProducts(List<Map<String, dynamic>> rows) async {
    await Future.delayed(const Duration(milliseconds: 150));
    int count = 0;
    for (final row in rows) {
      final name = '${row['name'] ?? row['Name'] ?? row['product_name'] ?? ''}'
          .trim();
      if (name.isEmpty) continue;
      final sellPrice = double.tryParse(
            '${row['sell_price'] ?? row['selling_price'] ?? row['Selling Price'] ?? 0}',
          ) ??
          0.0;
      final buyPrice = double.tryParse(
            '${row['buy_price'] ?? row['cost_price'] ?? row['Cost Price'] ?? 0}',
          ) ??
          0.0;
      final gst = double.tryParse(
            '${row['gst'] ?? row['gst_rate'] ?? row['GST %'] ?? 18}'
                .replaceAll('%', ''),
          ) ??
          18.0;
      final stock = double.tryParse(
            '${row['opening_stock'] ?? row['stock'] ?? row['Stock'] ?? 0}',
          ) ??
          0.0;
      await createProduct(
        ProductModel(
          id: '',
          name: name,
          brand: '${row['brand'] ?? row['Brand'] ?? 'Generic'}'.trim(),
          categoryId: 'cat-misc',
          categoryName:
              '${row['category'] ?? row['Category'] ?? 'General'}'.trim(),
          unitId: 'unit-pcs',
          unitName: '${row['unit'] ?? row['Unit'] ?? 'Pieces'}'.trim(),
          barcode: '${row['barcode'] ?? row['Barcode'] ?? ''}'.trim(),
          sku: '${row['sku'] ?? row['SKU'] ?? ''}'.trim(),
          hsnCode: '${row['hsn'] ?? row['hsn_code'] ?? row['HSN'] ?? ''}'.trim(),
          mrp: double.tryParse('${row['mrp'] ?? row['MRP'] ?? ''}'),
          sellingPrice: sellPrice,
          costPrice: buyPrice,
          gstRate: gst,
          trackStock: stock > 0 || sellPrice > 0,
          openingStock: stock,
          currentStock: stock,
          reorderPoint: double.tryParse(
                '${row['reorder_point'] ?? row['Reorder Point'] ?? 5}',
              ) ??
              5.0,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
      count++;
    }
    return count;
  }

  @override
  Future<bool> checkSkuAvailable(String sku, {String? excludeProductId}) async {
    final clean = sku.trim().toLowerCase();
    for (final p in _products) {
      if (excludeProductId != null && p.id == excludeProductId) continue;
      if (p.sku.toLowerCase() == clean) return false;
      for (final v in p.variants) {
        if (v.sku.toLowerCase() == clean) return false;
      }
    }
    return true;
  }

  @override
  Future<bool> checkProductNameAvailable(String name) async {
    final clean = name.trim().toLowerCase();
    if (clean.isEmpty) return true;
    return !_products.any((p) => p.name.trim().toLowerCase() == clean);
  }

  @override
  Future<List<String>> uploadProductImages(
    String productId,
    List<String> filePaths,
  ) async {
    final index = _products.indexWhere((p) => p.id == productId);
    if (index >= 0) {
      final existing = _products[index];
      final updatedUrls = {...existing.imageUrls, ...filePaths}.take(3).toList();
      _products[index] = existing.copyWith(imageUrls: updatedUrls);
      return updatedUrls;
    }
    return filePaths.take(3).toList();
  }

  @override
  Future<void> deleteProductImages(String productId, List<String> urls) async {
    final index = _products.indexWhere((p) => p.id == productId);
    if (index >= 0) {
      final existing = _products[index];
      _products[index] = existing.copyWith(
        imageUrls: existing.imageUrls.where((u) => !urls.contains(u)).toList(),
      );
    }
  }

  @override
  Future<Map<String, String>> getProductCustomFieldValues(String productId) async {
    final match = await getProductById(productId);
    return Map<String, String>.from(match?.customFieldValues ?? const {});
  }

  @override
  Future<void> upsertProductCustomFieldValues(
    String productId,
    Map<String, String> values,
  ) async {
    final index = _products.indexWhere((p) => p.id == productId);
    if (index >= 0) {
      final existing = _products[index];
      final merged = Map<String, String>.from(existing.customFieldValues)
        ..addAll(values);
      _products[index] = existing.copyWith(customFieldValues: merged);
    }
  }
}
