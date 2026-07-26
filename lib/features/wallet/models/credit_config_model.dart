import 'package:sure_wholesaler/generics/generic_firestore.dart';

class WalletConfigModel implements FirestoreModel {
  @override
  final String id;

  /// Credits deducted when user places a quick delivery order
  final int quickDeliveryCost;

  /// Credits deducted when user places a scheduled delivery order
  final int scheduleDeliveryCost;

  /// Bonus credits awarded when user places a scheduled delivery order
  final int scheduleDeliveryBonus;

  /// Bonus credits awarded on first signup
  final int signupBonus;

  WalletConfigModel({
    required this.id,
    required this.quickDeliveryCost,
    required this.scheduleDeliveryCost,
    required this.scheduleDeliveryBonus,
    required this.signupBonus,
  });

  factory WalletConfigModel.fromFirestore(Map<String, dynamic> map) {
    return WalletConfigModel(
      id: map['id'] ?? '',
      quickDeliveryCost: (map['quickDeliveryCost'] as num?)?.toInt() ?? 1,
      scheduleDeliveryCost:
          (map['scheduleDeliveryCost'] as num?)?.toInt() ?? 1,
      scheduleDeliveryBonus:
          (map['scheduleDeliveryBonus'] as num?)?.toInt() ?? 10,
      signupBonus: (map['signupBonus'] as num?)?.toInt() ?? 50,
    );
  }

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'quickDeliveryCost': quickDeliveryCost,
      'scheduleDeliveryCost': scheduleDeliveryCost,
      'scheduleDeliveryBonus': scheduleDeliveryBonus,
      'signupBonus': signupBonus,
    };
  }
}
