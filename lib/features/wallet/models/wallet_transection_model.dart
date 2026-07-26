import 'package:sure_wholesaler/generics/generic_firestore.dart';

enum TransactionType { credit, debit, reserve }

enum TransactionSource {
  purchase,
  bonus,
  admin,
  register,
  quickDelivery,
  scheduledDelivery,

  /// Funds moved from available → reserved when a subscription is placed (10x order value)
  subscriptionReserve,

  /// Funds actually deducted from reserved when a recurring subscription order fires
  subscriptionDeduct,
}

class WalletTransactionModel extends FirestoreModel {
  @override
  final String id;
  final String uid;

  final TransactionType type;
  final TransactionSource source;

  final int amount;

  /// Balance snapshots after this transaction
  final int totalAfter;
  final int reservedAfter;
  int get availableAfter => totalAfter - reservedAfter;

  /// Kept for backwards compatibility — equals availableAfter for new records
  int get balanceAfter => availableAfter;

  /// Reference (subscriptionId, orderId, jobId)
  final String? referenceId;
  final String? paymentId;
  final String? orderId;
  final String? description;

  final DateTime createdAt;

  WalletTransactionModel({
    required this.id,
    required this.uid,
    required this.type,
    required this.source,
    required this.amount,
    required this.totalAfter,
    required this.reservedAfter,
    required this.createdAt,
    this.referenceId,
    this.paymentId,
    this.orderId,
    this.description,
  });

  factory WalletTransactionModel.fromFirestore(
      String id, Map<String, dynamic> map) {
    // Migrate old records: balanceAfter was available, no reserved existed
    final legacyBalance = (map['balanceAfter'] as num?)?.toInt() ?? 0;
    final totalAfter = (map['totalAfter'] as num?)?.toInt() ??
        ((map['purchasedAfter'] as num?)?.toInt() ?? 0) +
            ((map['bonusAfter'] as num?)?.toInt() ?? 0);
    final resolvedTotal = totalAfter > 0 ? totalAfter : legacyBalance;

    return WalletTransactionModel(
      id: id,
      uid: map['uid'] ?? '',
      type: _parseType(map['type']),
      source: _parseSource(map['source']),
      amount: (map['amount'] as num?)?.toInt() ?? 0,
      totalAfter: resolvedTotal,
      reservedAfter: (map['reservedAfter'] as num?)?.toInt() ?? 0,
      referenceId: map['referenceId'],
      paymentId: map['paymentId'],
      orderId: map['orderId'],
      description: map['description'],
      createdAt: _parseDate(map['createdAt']),
    );
  }

  @override
  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'type': type.name,
      'source': source.name,
      'amount': amount,
      'totalAfter': totalAfter,
      'reservedAfter': reservedAfter,
      'availableAfter': availableAfter,
      'referenceId': referenceId,
      'paymentId': paymentId,
      'orderId': orderId,
      'description': description,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  static TransactionType _parseType(String? value) {
    switch (value) {
      case 'debit':
        return TransactionType.debit;
      case 'reserve':
        return TransactionType.reserve;
      default:
        return TransactionType.credit;
    }
  }

  static TransactionSource _parseSource(String? value) {
    switch (value) {
      case 'bonus':
        return TransactionSource.bonus;
      case 'admin':
        return TransactionSource.admin;
      case 'register':
        return TransactionSource.register;
      case 'quickDelivery':
        return TransactionSource.quickDelivery;
      case 'scheduledDelivery':
        return TransactionSource.scheduledDelivery;
      case 'subscriptionReserve':
        return TransactionSource.subscriptionReserve;
      case 'subscriptionDeduct':
        return TransactionSource.subscriptionDeduct;
      default:
        return TransactionSource.purchase;
    }
  }

  static DateTime _parseDate(dynamic value) {
    if (value == null) return DateTime.now();
    return DateTime.tryParse(value.toString()) ?? DateTime.now();
  }
}
