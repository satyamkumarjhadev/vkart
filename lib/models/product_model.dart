import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sure_wholesaler/core/constants/app_constants.dart';
import 'package:sure_wholesaler/generics/generic_firestore.dart';
import 'package:sure_wholesaler/models/pack_variant_model.dart';
 

class ProductModel implements FirestoreModel {
  @override
  final String? id;

  // Core info
  final String name;
  final String sku;
  final String categoryId;
  final String subCategoryId;

  final String categoryName;
  final String subCategoryName;
  final String unit;

  // Brand
  final String brandId;
  final String? brandName;

  // Content
  final String? supplierId;
  final String? description;
  final List<String> imageUrls;
  final String? hsnCode;
  final String gstRate;

  // IDs of variant docs in the top-level `variants` collection
  final List<String> variantIds;

  // Runtime-loaded variants (NOT stored in product doc, fetched separately)
  final List<PackVariant> packVariants;

  // Status & meta
  final bool isActive;
  final bool isStoryItem;

  /// Pre-computed list of available attribute options for UI filters
  /// e.g. {'colors': ['Red', 'Blue'], 'sizes': ['S', 'M', 'L']}
  final Map<String, List<String>> selectableOptions;

  // Timestamps
  final DateTime? createdAt;
  final DateTime? updatedAt;

  final List<String> tags;
  final Map<String, dynamic> specifications;

  String? supplier;

    ProductModel({
 
    this.id,
    required this.name,
    required this.sku,
    required this.categoryId,
    required this.subCategoryId,
    required this.unit,
    required this.variantIds,
    required this.packVariants,
    required this.isActive,
    required this.brandId,
    required this.brandName,
    required this.supplierId,
    required this.description,
    required this.imageUrls,
    this.createdAt,
    this.updatedAt,
    required this.isStoryItem,
    required this.hsnCode,
    required this.gstRate,
    required this.tags,
    required this.specifications,
    required this.selectableOptions,
    required this.categoryName,
    required this.subCategoryName,
  });

  /* -------------------------------------------------------------------------- */
  /*                                  HELPERS                                   */
  /* -------------------------------------------------------------------------- */

  List<PackVariant> get activePackVariants =>
      packVariants.where((v) => v.isActive).toList();

  PackVariant get defaultPackVariant => activePackVariants.isNotEmpty
      ? activePackVariants.first
      : packVariants.isNotEmpty
          ? packVariants.first
          : PackVariant.placeholder(id ?? '');

  PackVariant? getPackVariant(String variantId) {
    try {
      return packVariants.firstWhere((v) => v.id == variantId);
    } catch (_) {
      return null;
    }
  }

  /// Display helpers (NO extra price logic)
  double get displayPrice => defaultPackVariant.price;
  double? get displayMRP => defaultPackVariant.mrp;

  /* ---------- Convenience getters (delegate to defaultPackVariant) --------- */

  /// Selling price of the default pack variant
  double get price => defaultPackVariant.price;

  /// MRP of the default pack variant (nullable)
  double? get mrp => defaultPackVariant.mrp;

  /// Available stock from the default pack variant (runtime value, populated
  /// by the repository from the corresponding Inventory record).
  int get currentStock => defaultPackVariant.stock;

  /// Low-stock alert threshold from the default pack variant (runtime value,
  /// populated by the repository from the corresponding Inventory record).
  int get minStockAlert => defaultPackVariant.minStockAlert;

  /// Discount percentage derived from MRP vs selling price
  double? get discountPercent {
    final m = mrp;
    if (m != null && m > price) {
      return ((m - price) / m) * 100;
    }
    return null;
  }

  /// The selling price (alias for [price])
  double get discountedPrice => price;

  String get formattedPrice => AppConfig.formatPrice(price);
  String get formattedMRP => mrp != null ? AppConfig.formatPrice(mrp!) : '';

  /* -------------------------------------------------------------------------- */
  /*                              SERIALIZATION                                 */
  /* -------------------------------------------------------------------------- */

  factory ProductModel.fromMap(Map<String, dynamic> data, [String? docId]) {
    final productId = docId ?? data['id'] ?? '';

    // New format: variantIds list pointing to top-level variants collection
    final variantIds = List<String>.from(data['variantIds'] ?? []);

    // Backward compat: if old doc has embedded packVariants, load them inline
    // (repository will migrate these to the variants collection on next save)
    List<PackVariant> variants = [];
    if (variantIds.isEmpty && data['packVariants'] != null) {
      variants = (data['packVariants'] as List<dynamic>)
          .map((e) => PackVariant.fromMap(
                Map<String, dynamic>.from(e),
                productId: productId,
              ))
          .toList();
    }

    // Backward compat: flat price fields (very old docs)
    if (variantIds.isEmpty && variants.isEmpty && data['price'] != null) {
      final quantityMap = data['quantity'] is Map
          ? Map<String, dynamic>.from(data['quantity'] as Map)
          : null;
      final packSize = quantityMap != null
          ? (int.tryParse(quantityMap['value']?.toString() ?? '') ?? 1)
          : 1;
      variants = [
        PackVariant(
          sku: data['sku'] ?? '',
          attributes: const {},
          imageUrls: List<String>.from(data['imageUrls'] ?? []),
          pricingTiers: const [],
          moq: 1,
          weightUnit: 'g',
          inventory: null,
          id: '${productId}_pack_$packSize',
          productId: productId,
          packSize: packSize,
          price: (data['price'] as num? ?? 0.0).toDouble(),
          mrp: (data['mrp'] as num?)?.toDouble(),
          stock: (data['currentStock'] as num?)?.toInt() ?? 0,
          minStockAlert: (data['minStockAlert'] as num?)?.toInt() ?? 0,
          expiryDate: data['expiryDate'] as String?,
          isActive: true,
        ),
      ];
    }

    return ProductModel(
      id: productId is String && productId.isNotEmpty ? productId : null,
      name: data['name'] ?? '',
      sku: data['sku'] ?? '',
      categoryId: data['categoryId'] ?? '',
      subCategoryId: data['subCategoryId'] ?? '',
      unit: data['unit'] ?? '',
      brandId: data['brandId'],
      hsnCode: data['hsnCode'],
      gstRate: data['gstRate'] ?? '0%',
      tags: List<String>.from(data['tags'] ?? []),
      specifications: data['specifications'] != null
          ? Map<String, dynamic>.from(data['specifications'] as Map)
          : const {},
      brandName: data['brandName'],
      supplierId: data['supplierId'],
      description: data['description'],
      imageUrls: List<String>.from(data['imageUrls'] ?? []),
      isActive: data['isActive'] ?? true,
      isStoryItem: data['isStoryItem'] ?? false,
      variantIds: variantIds,
      selectableOptions: data['selectableOptions'] != null
          ? (data['selectableOptions'] as Map)
              .map((k, v) => MapEntry(k.toString(), List<String>.from(v)))
          : {},
      packVariants: variants,
      createdAt: _parseTimestamp(data['createdAt']),
      updatedAt: _parseTimestamp(data['updatedAt']),
      categoryName: data['categoryName'],
      subCategoryName: data['subCategoryName'],
    );
  }

  factory ProductModel.fromFirestore(
      DocumentSnapshot<Map<String, dynamic>> doc) {
    return ProductModel.fromMap(doc.data()!, doc.id);
  }
  @override
  Map<String, dynamic> toMap() => toFirestore();

  Map<String, dynamic> toFirestore() {
    final map = <String, dynamic>{
      'name': name,
      'sku': sku,
      'categoryId': categoryId,
      'subCategoryId': subCategoryId,
      'unit': unit,
      'variantIds': variantIds,
      'selectableOptions': selectableOptions,
      'isActive': isActive,
      'brandName': brandName,
      'categoryName': categoryName,
      'subCategoryName': subCategoryName,
      'isStoryItem': isStoryItem,
      'imageUrls': imageUrls,
      'tags': tags,
      'specifications': specifications,
      'gstRate': gstRate,
      'updatedAt': Timestamp.now(),
      if (brandId != null) 'brandId': brandId,
      if (supplierId != null) 'supplierId': supplierId,
      if (description != null) 'description': description,
      if (hsnCode != null) 'hsnCode': hsnCode,
    };

    if (id == null) {
      map['createdAt'] = Timestamp.now();
    }

    return map;
  }

  /// Returns a copy with variants attached (called by repository after fetching variants)
  ProductModel withVariants(List<PackVariant> variants) {
    return ProductModel(
      id: id,
      name: name,
      sku: sku,
      categoryId: categoryId,
      subCategoryId: subCategoryId,
      unit: unit,
      variantIds: variantIds,
      packVariants: variants,
      isActive: isActive,
      isStoryItem: isStoryItem,
      brandId: brandId,
      brandName: brandName,
      supplierId: supplierId,
      description: description,
      imageUrls: imageUrls,
      hsnCode: hsnCode,
      gstRate: gstRate,
      tags: tags,
      specifications: specifications,
      createdAt: createdAt,
      selectableOptions: selectableOptions,
      updatedAt: updatedAt,
      categoryName: categoryName,
      subCategoryName: subCategoryName,
    );
  }

  /* -------------------------------------------------------------------------- */
  /*                               UTILITIES                                    */
  /* -------------------------------------------------------------------------- */

  static DateTime? _parseTimestamp(dynamic value) {
    if (value == null) return null;
    if (value is Timestamp) return value.toDate();
    if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
    if (value is Map) {
      final seconds = value['_seconds'] ?? value['seconds'];
      final nanos = value['_nanoseconds'] ?? value['nanoseconds'] ?? 0;
      if (seconds != null) {
        return Timestamp(seconds as int, nanos as int).toDate();
      }
    }
    return null;
  }

  @override
  String toString() {
    return 'ProductModel(id: $id, name: $name, sku: $sku, categoryId: $categoryId, subCategoryId: $subCategoryId, unit: $unit, brandId: $brandId, brandName: $brandName, supplierId: $supplierId, description: $description, imageUrls: $imageUrls, packVariants: $packVariants, isActive: $isActive, isStoryItem: $isStoryItem, createdAt: $createdAt, updatedAt: $updatedAt)';
  }
}
