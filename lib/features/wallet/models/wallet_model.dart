import 'package:sure_wholesaler/generics/generic_firestore.dart';

class WalletModel implements FirestoreModel {
  @override
  final String id;

  /// Total money deposited into the wallet (never decremented by reservations)
  final int total;

  /// Amount locked/reserved for upcoming subscription orders
  final int reserved;

  /// Free balance = total - reserved
  int get available => total - reserved;

  final bool isLocked;
  final String? lockReason;

  final DateTime createdAt;
  final DateTime updatedAt;

  WalletModel({
    required this.id,
    required this.total,
    required this.reserved,
    this.isLocked = false,
    this.lockReason,
    required this.createdAt,
    required this.updatedAt,
  });

  factory WalletModel.fromFirestore(Map<String, dynamic> map) {
    return WalletModel(
      id: map['id'] ?? '',
      total: (map['total'] as num?)?.toInt() ??
          // migrate old structure: purchasedCredits + bonusCredits
          ((map['purchasedCredits'] as num?)?.toInt() ?? 0) +
              ((map['bonusCredits'] as num?)?.toInt() ?? 0),
      reserved: (map['reserved'] as num?)?.toInt() ?? 0,
      isLocked: map['isLocked'] ?? false,
      lockReason: map['lockReason'],
      createdAt: _parseDate(map['createdAt']),
      updatedAt: _parseDate(map['updatedAt']),
    );
  }

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'total': total,
      'reserved': reserved,
      'isLocked': isLocked,
      'lockReason': lockReason,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  static DateTime _parseDate(dynamic value) {
    if (value == null) return DateTime.now();
    return DateTime.tryParse(value.toString()) ?? DateTime.now();
  }
}
