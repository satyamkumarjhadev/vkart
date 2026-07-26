// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sure_wholesaler/models/delivery_model.dart';
import 'package:sure_wholesaler/models/product_model.dart';

import 'package:sure_wholesaler/core/constants/app_status.dart';
import 'package:sure_wholesaler/features/wallet/models/wallet_transection_model.dart';
import 'package:sure_wholesaler/models/UserModel.dart';
import 'package:sure_wholesaler/models/address_model.dart';
import 'package:sure_wholesaler/models/pack_variant_model.dart';
import 'package:sure_wholesaler/models/warehouse_model.dart';
import 'package:sure_wholesaler/screens/cart/repeat_schdule_model.dart';

/// Holds per-product order info: which pack variant, how many packs, and price snapshot
class OrderProductDetail {
  final String packVariantId;
  final int packSize;
  final double pricePerPack;
  final double? mrpPerPack; // null on old orders that predate this field
  final int quantity; // number of packs ordered
  final double finalAmount;

  OrderProductDetail({
    required this.packVariantId,
    required this.packSize,
    required this.pricePerPack,
    this.mrpPerPack,
    required this.quantity,
    required this.finalAmount,
  });

  int get totalUnits => quantity * packSize;
  double get lineTotal => pricePerPack * quantity;
  double get mrpLineTotal => (mrpPerPack ?? pricePerPack) * quantity;

  Map<String, dynamic> toMap() => {
        'packVariantId': packVariantId,
        'packSize': packSize,
        'finalAmount': finalAmount,
        'pricePerPack': pricePerPack,
        if (mrpPerPack != null) 'mrpPerPack': mrpPerPack,
        'quantity': quantity,
      };

  factory OrderProductDetail.fromMap(Map<String, dynamic> map) {
    return OrderProductDetail(
      packVariantId: map['packVariantId'] ?? '',
      packSize: (map['packSize'] as num?)?.toInt() ?? 1,
      finalAmount: (map['finalAmount'] as num?)?.toDouble() ?? 0.0,
      pricePerPack: (map['pricePerPack'] as num?)?.toDouble() ?? 0.0,
      mrpPerPack: (map['mrpPerPack'] as num?)?.toDouble(),
      quantity: (map['quantity'] as num?)?.toInt() ?? 1,
    );
  }
}

class OrderModel {
  final String? id;

  // User
  final String userId;
  final UserModel user;

  // Address
  final UserAddressModel deliveryAddress;

  // Order info
  final DeliveryType deliveryType;
  final String orderNumber;
  final List<ProductModel> products;
  final Map<String, OrderProductDetail>
      productDetails; // productId -> order detail

  // Coupon
  final String? appliedCouponCode;

  // Pricing
  final double subtotal;
  final double discount;
  final double deliveryCharge;
  final double total;

  // Status & payment
  final String status;
  final String? paymentMethod;
  final String? paymentStatus;
  final String? notes;

  final DeliveryChargeProfile deliveryConfig;
  final DeliveryBoyChargeProfile deliveryBoyConfig;
  final WarehouseTaxConfig taxConfig;

  final String? deliveryAgentId;

  // Set by Cloud Function when this order was auto-created from a subscription
  final String? subscriptionId;

  // Meta

  final DateTime createdAt;
  final DateTime updatedAt;
  final String warehouseId;

// time slot to get the order

// to repeat cycle this will be daily , weekly , mid-weekly, monthly
  final RepeatSchedule? repeatSchedule;

  final WalletTransactionModel? walletTransaction;

  OrderModel({
    this.repeatSchedule,
    required this.warehouseId,
    required this.deliveryConfig,
    required this.deliveryBoyConfig,
    required this.taxConfig,
    required this.deliveryType,
    this.id,
    this.walletTransaction,
    required this.userId,
    this.deliveryAgentId,
    this.subscriptionId,
    required this.user,
    required this.deliveryAddress,
    required this.orderNumber,
    required this.products,
    this.productDetails = const {},
    this.appliedCouponCode,
    required this.subtotal,
    this.discount = 0,
    this.deliveryCharge = 0,
    required this.total,
    this.status = OrderStatus.pending,
    this.paymentMethod,
    this.paymentStatus,
    this.notes,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'warehouseId': warehouseId,
      'userId': userId,
      if (repeatSchedule != null)
        'repeatSchedule': {
          'frequency': repeatSchedule!.frequency.name,
          'weekday': repeatSchedule!.weekday?.name,
          'weekdays': repeatSchedule!.weekdays?.map((e) => e.name).toList(),
          'dayOfMonth': repeatSchedule!.dayOfMonth,
          'timeSlot': {
            'hour': repeatSchedule!.timeSlot.hour,
            'minute': repeatSchedule!.timeSlot.minute,
          },
        },
      'user': user.toMap(),
      'walletTransaction': walletTransaction?.toMap(),
      'deliveryAgentId': deliveryAgentId,
      if (subscriptionId != null) 'subscriptionId': subscriptionId,
      'deliveryAddress': deliveryAddress.toMap(),
      'orderNumber': orderNumber,
      'products': products.map((e) {
        final map = e.toFirestore();
        if (e.id != null) map['id'] = e.id;
        return map;
      }).toList(),
      'productDetails':
          productDetails.map((key, value) => MapEntry(key, value.toMap())),
      if (appliedCouponCode != null) 'appliedCouponCode': appliedCouponCode,
      'subtotal': subtotal,
      'discount': discount,
      'deliveryCharge': deliveryCharge,
      'total': total,
      'status': status,
      'paymentMethod': paymentMethod,
      'deliveryType': deliveryType.name,
      'paymentStatus': paymentStatus,
      'notes': notes,
      'deliveryConfig': deliveryConfig.toMap(),
      'deliveryBoyConfig': deliveryBoyConfig.toMap(),
      'taxConfig': taxConfig.toMap(),
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory OrderModel.fromMap(Map<String, dynamic> map, String docId) {
    final repeatScheduleMap = map['repeatSchedule'] as Map<String, dynamic>?;
    final RepeatSchedule? repeatSchedule = repeatScheduleMap == null
        ? null
        : RepeatSchedule(
            frequency: OrderFrequency.values.firstWhere(
              (e) => e.name == repeatScheduleMap['frequency'],
              orElse: () => OrderFrequency.daily,
            ),
            weekday: repeatScheduleMap['weekday'] != null
                ? WeekDay.values.firstWhere(
                    (e) => e.name == repeatScheduleMap['weekday'],
                    orElse: () => WeekDay.monday,
                  )
                : null,
            weekdays: repeatScheduleMap['weekdays'] != null
                ? List<WeekDay>.from(
                    (repeatScheduleMap['weekdays'] as List).map(
                      (e) => WeekDay.values.firstWhere((w) => w.name == e),
                    ),
                  )
                : null,
            dayOfMonth: (repeatScheduleMap['dayOfMonth'] as num?)?.toInt(),
            timeSlot: TimeOfDay(
              hour: (repeatScheduleMap['timeSlot']?['hour'] as num?)?.toInt() ??
                  0,
              minute:
                  (repeatScheduleMap['timeSlot']?['minute'] as num?)?.toInt() ??
                      0,
            ),
          );

    final deliveryType = map['deliveryType'] != null
        ? DeliveryType.values.firstWhere(
            (e) => e.name == map['deliveryType'],
            orElse: () => DeliveryType.quick,
          )
        : DeliveryType.quick;

    // Parse timestamps safely (can be null when using serverTimestamp)
    DateTime createdAt = DateTime.now();

    DateTime updatedAt = DateTime.now();

    if (map['createdAt'] != null) {
      if (map['createdAt'] is Timestamp) {
        createdAt = (map['createdAt'] as Timestamp).toDate();
      }
    }
    if (map['updatedAt'] != null) {
      if (map['updatedAt'] is Timestamp) {
        updatedAt = (map['updatedAt'] as Timestamp).toDate();
      }
    }

    // Parse products safely
    List<ProductModel> products = [];
    if (map['products'] != null && map['products'] is List) {
      products = (map['products'] as List<dynamic>).map((e) {
        final pMap = Map<String, dynamic>.from(e as Map);
        return ProductModel.fromMap(pMap, pMap['id']?.toString() ?? '');
      }).toList();
    }

    // Parse productDetails (new pack variant format)
    Map<String, OrderProductDetail> productDetails = {};
    if (map['productDetails'] != null && map['productDetails'] is Map) {
      productDetails = (map['productDetails'] as Map).map(
        (key, value) => MapEntry(
          key.toString(),
          OrderProductDetail.fromMap(Map<String, dynamic>.from(value as Map)),
        ),
      );
    }

    WalletTransactionModel? walletTransaction;
    if (map['walletTransaction'] != null) {
      walletTransaction = WalletTransactionModel.fromFirestore(
        '', // ID is usually not stored inside the nested map
        Map<String, dynamic>.from(map['walletTransaction'] as Map),
      );
    }

    return OrderModel(
      id: docId,
      userId: map['userId'] ?? '',
      deliveryType: deliveryType,
      warehouseId: map['warehouseId'] ?? '',
      repeatSchedule: repeatSchedule,
      deliveryAgentId: map["deliveryAgentId"],
      subscriptionId: map['subscriptionId'] as String?,
      user: map['user'] != null
          ? UserModel.fromMap(
              Map<String, dynamic>.from(map['user'] as Map),
              (map['user'] as Map)['userId']?.toString() ?? docId,
            )
          : UserModel.empty(),
      deliveryAddress: map['deliveryAddress'] != null
          ? UserAddressModel.fromMap(
              Map<String, dynamic>.from(map['deliveryAddress'] as Map))
          : UserAddressModel.empty(),
      orderNumber: map['orderNumber'] ?? '',
      products: products,
      productDetails: productDetails,
      appliedCouponCode: map['appliedCouponCode'] as String?,
      subtotal: (map['subtotal'] as num? ?? 0).toDouble(),
      walletTransaction: walletTransaction ??
          WalletTransactionModel(
              id: '',
              uid: map['userId'] ?? '',
              type: TransactionType.debit,
              source: TransactionSource.purchase,
              amount: (map['total'] as num? ?? 0).toInt(),
              totalAfter: 0,
              reservedAfter: 0,
              createdAt: createdAt,
              description: "",
              orderId: "",
              referenceId: "",
              paymentId: ""),
      discount: (map['discount'] as num? ?? 0).toDouble(),
      deliveryCharge: (map['deliveryCharge'] as num? ?? 0).toDouble(),
      total: (map['total'] as num? ?? 0).toDouble(),
      status: map['status'] ?? OrderStatus.pending,
      paymentMethod: map['paymentMethod'],
      paymentStatus: map['paymentStatus'],
      notes: map['notes'],
      createdAt: createdAt,
      updatedAt: updatedAt,
      deliveryConfig: DeliveryChargeProfile.fromMap(
        map['deliveryConfig'] != null
            ? Map<String, dynamic>.from(map['deliveryConfig'] as Map)
            : {},
      ),
      deliveryBoyConfig: DeliveryBoyChargeProfile.fromMap(
        map['deliveryBoyConfig'] != null
            ? Map<String, dynamic>.from(map['deliveryBoyConfig'] as Map)
            : {},
      ),
      taxConfig: WarehouseTaxConfig.fromMap(
        map['taxConfig'] != null
            ? Map<String, dynamic>.from(map['taxConfig'] as Map)
            : {},
      ),
    );
  }

  OrderModel copyWith({
    String? id,
    String? userId,
    UserModel? user,
    UserAddressModel? deliveryAddress,
    String? warehouseId,
    String? orderNumber,
    List<ProductModel>? products,
    Map<String, OrderProductDetail>? productDetails,
    Object? appliedCouponCode = _sentinel,
    RepeatSchedule? repeatSchedule,
    DeliveryChargeProfile? deliveryConfig,
    DeliveryBoyChargeProfile? deliveryBoyConfig,
    WarehouseTaxConfig? taxConfig,
    double? subtotal,
    String? deliveryAgentId,
    double? discount,
    WalletTransactionModel? walletTransaction,
    double? deliveryCharge,
    double? total,
    String? status,
    String? paymentMethod,
    DeliveryType? deliveryType,
    String? paymentStatus,
    String? notes,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return OrderModel(
      warehouseId: warehouseId ?? this.warehouseId,
      id: id ?? this.id,
      userId: userId ?? this.userId,
      deliveryAgentId: deliveryAgentId ?? this.deliveryAgentId,
      user: user ?? this.user,
      walletTransaction: walletTransaction ?? this.walletTransaction,
      deliveryAddress: deliveryAddress ?? this.deliveryAddress,
      repeatSchedule: repeatSchedule ?? this.repeatSchedule,
      deliveryConfig: deliveryConfig ?? this.deliveryConfig,
      deliveryBoyConfig: deliveryBoyConfig ?? this.deliveryBoyConfig,
      taxConfig: taxConfig ?? this.taxConfig,
      orderNumber: orderNumber ?? this.orderNumber,
      products: products ?? this.products,
      productDetails: productDetails ?? this.productDetails,
      appliedCouponCode: appliedCouponCode == _sentinel
          ? this.appliedCouponCode
          : appliedCouponCode as String?,
      subtotal: subtotal ?? this.subtotal,
      discount: discount ?? this.discount,
      deliveryCharge: deliveryCharge ?? this.deliveryCharge,
      total: total ?? this.total,
      deliveryType: deliveryType ?? this.deliveryType,
      status: status ?? this.status,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  static const Object _sentinel = Object();

  bool get isSubscriptionOrder =>
      subscriptionId != null && subscriptionId!.isNotEmpty;

  bool get isPending => status == OrderStatus.pending;
  bool get isConfirmed => status == OrderStatus.confirmed;
  bool get isProcessing => status == OrderStatus.processing;

  bool get isShipped => status == OrderStatus.shipped;
  bool get isOutForDelivery => status == OrderStatus.outForDelivery;
  bool get isDelivered => status == OrderStatus.delivered;
  bool get isCancelled => status == OrderStatus.cancelled;

  @override
  String toString() {
    return '''OrderModel(id: $id, userId: $userId, warehouseId: $warehouseId,    user: $user, deliveryAddress: $deliveryAddress, orderNumber: $orderNumber, products: $products, subtotal: $subtotal, discount: $discount, deliveryCharge: $deliveryCharge, total: $total, status: $status, deliveryAgentId: $deliveryAgentId, paymentMethod: $paymentMethod, paymentStatus: $paymentStatus, notes: $notes,walletTransaction: $walletTransaction,createdAt: $createdAt, updatedAt: $updatedAt, deliveryConfig: $deliveryConfig, deliveryBoyConfig: $deliveryBoyConfig, taxConfig: $taxConfig,  repeatSchedule: $repeatSchedule, deliveryType: $deliveryType
    )''';
  }
}
