 
import 'package:sure_wholesaler/generics/generic_firestore.dart';

class CreditPackageModel extends FirestoreModel {
  @override
  final String id;
  final String name;

  final int credits;
  final int bonusCredits;

  final double price;

  final bool isActive;

  final DateTime? validTill;

  CreditPackageModel({
    required this.id,
    required this.name,
    required this.credits,
    required this.bonusCredits,
    required this.price,
    required this.isActive,
    this.validTill,
  });

  factory CreditPackageModel.fromFirestore(String id, Map<String, dynamic> map) {
    return CreditPackageModel(
      id: id,
      name: map['name'] ?? '',
      credits: map['credits'] ?? 0,
      bonusCredits: map['bonusCredits'] ?? 0,
      price: (map['price'] ?? 0).toDouble(),
      isActive: map['isActive'] ?? true,
      validTill: map['validTill'] != null
          ? DateTime.tryParse(map['validTill'])
          : null,
    );
  }

  @override
  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'credits': credits,
      'bonusCredits': bonusCredits,
      'price': price,
      'isActive': isActive,
      'validTill': validTill?.toIso8601String(),
    };
  }
}