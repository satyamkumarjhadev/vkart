import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:sure_wholesaler/core/constants/collections.dart';
import 'package:sure_wholesaler/features/wallet/models/credit_config_model.dart';
import 'package:sure_wholesaler/features/wallet/models/credit_package_model.dart';

class WalletCreditDataPush {
  final FirebaseFirestore _firestore;

  WalletCreditDataPush({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'vkart-store');

  List<WalletConfigModel> get _configs => [
        WalletConfigModel(
          id: 'global',
          quickDeliveryCost: 1,
          scheduleDeliveryCost: 1,
          scheduleDeliveryBonus: 10,
          signupBonus: 50,
        ),
      ];

  List<CreditPackageModel> get _packages => [
        CreditPackageModel(
          id: 'credit_package_50',
          name: 'Starter Pack',
          credits: 50,
          bonusCredits: 10,
          price: 99,
          isActive: true,
        ),
        CreditPackageModel(
          id: 'credit_package_120',
          name: 'Value Pack',
          credits: 120,
          bonusCredits: 30,
          price: 199,
          isActive: true,
        ),
        CreditPackageModel(
          id: 'credit_package_250',
          name: 'Power Pack',
          credits: 250,
          bonusCredits: 70,
          price: 399,
          isActive: true,
        ),
        CreditPackageModel(
          id: 'credit_package_500',
          name: 'Ultimate Pack',
          credits: 500,
          bonusCredits: 150,
          price: 699,
          isActive: true,
        ),
      ];

  Future<void> pushData() async {
    await clearData();

    debugPrint('Pushing wallet credit config and packages...');

    final batch = _firestore.batch();

    for (final config in _configs) {
      batch.set(
        _firestore.collection(Collections.creditConfig).doc(config.id),
        config.toMap(),
      );
    }

    for (final package in _packages) {
      batch.set(
        _firestore.collection(Collections.creditPackages).doc(package.id),
        package.toMap(),
      );
    }

    await batch.commit();

    debugPrint('Wallet credit data pushed successfully.');
  }

  Future<void> clearData() async {
    debugPrint('Clearing wallet credit data...');

    await _deleteCollection(Collections.creditConfig);
    await _deleteCollection(Collections.creditPackages);

    debugPrint('Wallet credit data cleared.');
  }

  Future<void> _deleteCollection(String collectionPath) async {
    final snapshot = await _firestore.collection(collectionPath).get();

    const chunkSize = 500;

    for (int i = 0; i < snapshot.docs.length; i += chunkSize) {
      final batch = _firestore.batch();

      final end = (i + chunkSize > snapshot.docs.length)
          ? snapshot.docs.length
          : i + chunkSize;

      for (final doc in snapshot.docs.sublist(i, end)) {
        batch.delete(doc.reference);
      }

      await batch.commit();
    }
  }
}
