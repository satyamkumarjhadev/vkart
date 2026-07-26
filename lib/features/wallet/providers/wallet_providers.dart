// ============================================================
// WALLET
// ============================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sure_wholesaler/core/constants/app_constants.dart';
import 'package:sure_wholesaler/features/wallet/models/credit_config_model.dart';
import 'package:sure_wholesaler/features/wallet/models/credit_package_model.dart';
import 'package:sure_wholesaler/features/wallet/models/wallet_model.dart';
import 'package:sure_wholesaler/features/wallet/models/wallet_transection_model.dart';
import 'package:sure_wholesaler/features/wallet/usages/wallet_usage.dart';
import 'package:sure_wholesaler/generics/generic_firestore.dart';

final walletRepositoryProvider = Provider<FirestoreRepository<WalletModel>>(
  (ref) => FirestoreRepository<WalletModel>(
    collectionPath: AppCollections.wallets,
    fromFirestore: (doc) =>
        WalletModel.fromFirestore(doc.data() as Map<String, dynamic>),
  ),
);

final userWalletProvider = StreamProvider.family<WalletModel?, String>((
  ref,
  uid,
) {
  return ref.read(walletRepositoryProvider).streamById(uid);
});

// ============================================================
// WALLET TRANSACTIONS
// ============================================================

final walletTransactionRepositoryProvider =
    Provider<FirestoreRepository<WalletTransactionModel>>(
  (ref) => FirestoreRepository<WalletTransactionModel>(
    collectionPath: AppCollections.walletTransactions,
    fromFirestore: (doc) => WalletTransactionModel.fromFirestore(
      doc.id,
      doc.data() as Map<String, dynamic>,
    ),
  ),
);

final userWalletTransactionsProvider =
    StreamProvider.family<List<WalletTransactionModel>, String>((ref, uid) {
  return ref.read(walletTransactionRepositoryProvider).streamQuery(
        (q) => q
            .where('uid', isEqualTo: uid)
            .orderBy('createdAt', descending: true),
      );
});

// ============================================================
// CREDIT CONFIG
// ============================================================

final creditConfigRepositoryProvider =
    Provider<FirestoreRepository<WalletConfigModel>>(
  (ref) => FirestoreRepository<WalletConfigModel>(
    collectionPath: AppCollections.creditConfig,
    fromFirestore: (doc) =>
        WalletConfigModel.fromFirestore(doc.data() as Map<String, dynamic>),
  ),
);

final creditConfigProvider = StreamProvider<WalletConfigModel?>((ref) {
  return ref
      .read(creditConfigRepositoryProvider)
      .streamAll()
      .map((list) => list.isNotEmpty ? list.first : null);
});

// ============================================================
// WALLET USAGE PROVIDER
// ============================================================

final walletUsageProvider = Provider<WalletUsage>((ref) {
  return WalletUsage();
});

// ============================================================
// WALLET BALANCE (COMPUTEDuserWalletBalanceProvider)
// ============================================================

final userWalletBalanceProvider = Provider.family<int, String>((ref, uid) {
  final walletAsync = ref.watch(userWalletProvider(uid));
  return walletAsync.when(
    data: (wallet) => wallet?.available ?? 0,
    loading: () => 0,
    error: (_, __) => 0,
  );
});

final activeCreditPackagesProvider = StreamProvider<List<CreditPackageModel>>((
  ref,
) {
  return ref.read(creditPackageRepositoryProvider).streamQuery(
      (q) => q.where('isActive', isEqualTo: true).orderBy('price'));
});
final creditPackageRepositoryProvider =
    Provider<FirestoreRepository<CreditPackageModel>>(
  (ref) => FirestoreRepository<CreditPackageModel>(
    collectionPath: AppCollections.creditPackages,
    fromFirestore: (doc) => CreditPackageModel.fromFirestore(
      doc.id,
      doc.data() as Map<String, dynamic>,
    ),
  ),
);
