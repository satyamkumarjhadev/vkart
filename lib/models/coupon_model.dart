import 'package:cloud_firestore/cloud_firestore.dart';

/// 🔹 Coupon Types
enum CouponType {
  percentage,
  flat,
  bogo,
  subscription,
}

/// 🔹 Where coupon applies
enum ApplyOn {
  allProducts,
  category,
  products,
}

class CouponModel {
  final String code;
  final CouponType type;

  /// percentage / flat
  final double? value;
  final double? maxDiscount;

  /// BOGO
  final int? buyQty;
  final int? getQty;

  final DateTime expiryDate;
  final DateTime activeDate;

  final double minOrder;

  final int maxUsage;
  final int usedCount;
  final int maxUsagePerUser;

  final bool isActive;

  final ApplyOn applyOn;
  final String? applicableCategory;
  final List<String> applicableProducts;

  const CouponModel({
    required this.code,
    required this.type,
    this.value,
    this.maxDiscount,
    this.buyQty,
    this.getQty,
    required this.expiryDate,
    required this.activeDate,
    required this.minOrder,
    required this.maxUsage,
    required this.usedCount,
    required this.isActive,
    required this.applyOn,
    this.maxUsagePerUser = 1,
    this.applicableCategory,
    this.applicableProducts = const [],
  });

  /// Empty fallback instance
  factory CouponModel.empty() => CouponModel(
        code: '',
        type: CouponType.flat,
        value: 0,
        maxDiscount: 0,
        buyQty: 0,
        getQty: 0,
        expiryDate: DateTime(2099),
        activeDate: DateTime(2000),
        minOrder: 0,
        maxUsage: 0,
        usedCount: 0,
        isActive: false,
        applyOn: ApplyOn.allProducts,
        maxUsagePerUser: 0,
        applicableProducts: const [],
      );

  /* ------------------------------------------------ */
  /*                  FROM MAP                        */
  /* ------------------------------------------------ */

  factory CouponModel.fromMap(Map<String, dynamic> map) {
    DateTime parseTs(dynamic v, {required bool future}) {
      if (v is Timestamp) return v.toDate();
      if (v is String) {
        final parsed = DateTime.tryParse(v);
        if (parsed != null) return parsed;
      }
      return future ? DateTime(2099) : DateTime(2000);
    }

    return CouponModel(
      code: map['code'] ?? '',
      type: CouponType.values.firstWhere(
        (e) => e.name == (map['type'] ?? 'percentage'),
        orElse: () => CouponType.percentage,
      ),
      value: (map['value'] as num?)?.toDouble(),
      maxDiscount: (map['maxDiscount'] as num?)?.toDouble(),
      buyQty: map['buyQty'],
      getQty: map['getQty'],
      expiryDate: parseTs(map['expiryDate'], future: true),
      activeDate: parseTs(map['activeDate'], future: false),
      minOrder: (map['minOrder'] ?? 0).toDouble(),
      maxUsage: (map['maxUsage'] ?? 0),
      usedCount: (map['usedCount'] ?? 0),
      maxUsagePerUser: (map['maxUsagePerUser'] ?? 1),
      isActive: map['isActive'] ?? false,
      applyOn: ApplyOn.values.firstWhere(
        (e) => e.name == (map['applyOn'] ?? 'allProducts'),
        orElse: () => ApplyOn.allProducts,
      ),
      applicableCategory: map['applicableCategory'],
      applicableProducts: List<String>.from(map['applicableProducts'] ?? []),
    );
  }

  /* ------------------------------------------------ */
  /*                   TO MAP                         */
  /* ------------------------------------------------ */

  Map<String, dynamic> toMap() {
    return {
      'code': code,
      'type': type.name,
      'value': value,
      'maxDiscount': maxDiscount,
      'buyQty': buyQty,
      'getQty': getQty,
      'expiryDate': Timestamp.fromDate(expiryDate),
      'activeDate': Timestamp.fromDate(activeDate),
      'minOrder': minOrder,
      'maxUsage': maxUsage,
      'usedCount': usedCount,
      'maxUsagePerUser': maxUsagePerUser,
      'isActive': isActive,
      'applyOn': applyOn.name,
      'applicableCategory': applicableCategory,
      'applicableProducts': applicableProducts,
    };
  }

  /* ------------------------------------------------ */
  /*                 VALIDATIONS                      */
  /* ------------------------------------------------ */

  bool get isExpired => DateTime.now().isAfter(expiryDate);

  bool get isStarted => DateTime.now().isAfter(activeDate);

  bool get isUsageExceeded => usedCount >= maxUsage;

  bool get isValidStructure {
    switch (type) {
      case CouponType.bogo:
        return buyQty != null && getQty != null;

      case CouponType.percentage:
      case CouponType.flat:
      case CouponType.subscription:
        return value != null;
    }
  }

  bool canApply(double cartTotal) {
    if (!isActive) return false;
    if (!isStarted) return false;
    if (isExpired) return false;
    if (isUsageExceeded) return false;
    if (cartTotal < minOrder) return false;
    if (!isValidStructure) return false;
    return true;
  }

  bool canApplyForUser(double cartTotal, int userTimesUsed) {
    if (!canApply(cartTotal)) return false;
    if (userTimesUsed >= maxUsagePerUser) return false;
    return true;
  }

  /* ------------------------------------------------ */
  /*              DISCOUNT CALCULATION                */
  /* ------------------------------------------------ */

  double calculateDiscount(double cartTotal) {
    double discount = 0;

    switch (type) {
      case CouponType.percentage:
        discount = (cartTotal * (value ?? 0)) / 100;
        break;

      case CouponType.flat:
        discount = value ?? 0;
        break;

      case CouponType.subscription:
        discount = (cartTotal * (value ?? 0)) / 100;
        break;

      case CouponType.bogo:
        return 0;
    }

    if (maxDiscount != null && discount > maxDiscount!) {
      return maxDiscount!;
    }

    return discount;
  }

  /// For BOGO
  int calculateFreeItems(int quantity) {
    if (type != CouponType.bogo || buyQty == null || getQty == null) {
      return 0;
    }

    return (quantity ~/ buyQty!) * getQty!;
  }

  /* ------------------------------------------------ */
  /*          PRODUCT / CATEGORY CHECK                */
  /* ------------------------------------------------ */

  bool isApplicableToProduct(String productId, String categoryId) {
    switch (applyOn) {
      case ApplyOn.allProducts:
        return true;

      case ApplyOn.category:
        return categoryId == applicableCategory;

      case ApplyOn.products:
        return applicableProducts.contains(productId);
    }
  }

  /* ------------------------------------------------ */
  /*               ERROR MESSAGE                      */
  /* ------------------------------------------------ */

  String? rejectReason(double cartTotal, int userTimesUsed) {
    if (!isActive) return 'Coupon is not active';
    if (!isStarted) return 'Coupon is not yet valid';
    if (isExpired) return 'Coupon has expired';
    if (isUsageExceeded) return 'Coupon usage limit reached';
    if (cartTotal < minOrder) {
      return 'Minimum order ₹${minOrder.toStringAsFixed(0)} required';
    }
    if (!isValidStructure) return 'Invalid coupon configuration';
    if (userTimesUsed >= maxUsagePerUser) {
      return 'Usage limit per user reached';
    }
    return null;
  }
}
