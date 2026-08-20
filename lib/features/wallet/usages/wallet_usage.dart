import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:sure_wholesaler/core/constants/app_constants.dart';
import 'package:sure_wholesaler/features/wallet/models/wallet_transection_model.dart';
import 'package:sure_wholesaler/models/delivery_model.dart';
import 'package:sure_wholesaler/models/pack_variant_model.dart';

class WalletUsage {
  final _fs = FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'vkart-store');

  CollectionReference get _wallets => _fs.collection(AppCollections.wallets);
  CollectionReference get _txns =>
      _fs.collection(AppCollections.walletTransactions);
  CollectionReference get _config =>
      _fs.collection(AppCollections.creditConfig);

  // ── Helpers ───────────────────────────────────────────────────────────────

  static int? _readInt(Map<String, dynamic> map, String key) {
    final v = map[key];
    if (v == null) return null;
    return (v as num).toInt();
  }

  /// Returns (total, reserved, available). Handles migration from old structure.
  static (int, int, int) _balances(Map<String, dynamic> snap) {
    final total = _readInt(snap, 'total') ??
        (_readInt(snap, 'purchasedCredits') ?? 0) +
            (_readInt(snap, 'bonusCredits') ?? 0);
    final reserved = _readInt(snap, 'reserved') ?? 0;
    return (total, reserved, total - reserved);
  }

  // ── Signup bonus ──────────────────────────────────────────────────────────

  Future<void> addSignupBonus({required String uid}) async {
    final configDoc = await _config.doc('global').get();
    final data = configDoc.data() as Map<String, dynamic>?;
    final int bonus = (data?['signupBonus'] as num?)?.toInt() ?? 50;
    if (bonus <= 0) return;
    await addCredits(
      uid: uid,
      amount: bonus,
      source: TransactionSource.register,
      description: 'Welcome bonus on signup',
    );
  }

  // ── Scheduled delivery bonus ──────────────────────────────────────────────

  Future<void> awardScheduledDeliveryBonus({
    required String uid,
    required String orderId,
  }) async {
    final configDoc = await _config.doc('global').get();
    final data = configDoc.data() as Map<String, dynamic>?;
    final int reward = (data?['scheduleDeliveryBonus'] as num?)?.toInt() ?? 10;
    if (reward <= 0) return;
    await addCredits(
      uid: uid,
      amount: reward,
      source: TransactionSource.bonus,
      description: 'Bonus for scheduled delivery',
    );
  }

  // ── Reserve for subscription ──────────────────────────────────────────────
  //
  // Called when a new subscription is placed.
  // Requires available >= orderTotal, then moves that amount to reserved.

  Future<void> reserveForSubscription({
    required String uid,
    required String subscriptionId,
    required int orderTotal,
  }) async {
    final reserveAmount = orderTotal;
    final walletRef = _wallets.doc(uid);

    await _fs.runTransaction((tx) async {
      final snap =
          (await tx.get(walletRef)).data() as Map<String, dynamic>? ?? {};
      final (total, reserved, available) = _balances(snap);

      if (available < reserveAmount) {
        throw Exception(
          'Insufficient balance. Need ₹$reserveAmount available, '
          'but only ₹$available is available.',
        );
      }

      final newReserved = reserved + reserveAmount;
      tx.set(
          walletRef,
          {
            'total': total,
            'reserved': newReserved,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true));

      tx.set(_txns.doc(), {
        'uid': uid,
        'type': 'reserve',
        'source': 'subscriptionReserve',
        'amount': reserveAmount,
        'totalAfter': total,
        'reservedAfter': newReserved,
        'availableAfter': total - newReserved,
        'referenceId': subscriptionId,
        'description': 'Reserved for subscription',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // ── Deduct reserved for recurring order ──────────────────────────────────
  //
  // Called by the cloud function each time a recurring subscription order fires.
  // Subtracts orderTotal from both reserved and total (money is now spent).

  Future<void> deductReservedForSubscription({
    required String uid,
    required String subscriptionId,
    required String orderId,
    required int orderTotal,
  }) async {
    final walletRef = _wallets.doc(uid);

    await _fs.runTransaction((tx) async {
      final snap =
          (await tx.get(walletRef)).data() as Map<String, dynamic>? ?? {};
      final total = _readInt(snap, 'total') ?? 0;
      final reserved = _readInt(snap, 'reserved') ?? 0;

      if (reserved < orderTotal) {
        throw Exception(
          'Reserved balance ($reserved) is less than order total ($orderTotal).',
        );
      }

      final newTotal = total - orderTotal;
      final newReserved = reserved - orderTotal;

      tx.set(
          walletRef,
          {
            'total': newTotal,
            'reserved': newReserved,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true));

      tx.set(_txns.doc(), {
        'uid': uid,
        'type': 'debit',
        'source': 'subscriptionDeduct',
        'amount': orderTotal,
        'totalAfter': newTotal,
        'reservedAfter': newReserved,
        'availableAfter': newTotal - newReserved,
        'referenceId': subscriptionId,
        'orderId': orderId,
        'description': 'Subscription order payment',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // ── Purchase credits (top-up) ─────────────────────────────────────────────

  Future<void> purchaseCredits({
    required String uid,
    required int credits,
    required String paymentId,
  }) async {
    final walletRef = _wallets.doc(uid);

    await _fs.runTransaction((tx) async {
      final snap =
          (await tx.get(walletRef)).data() as Map<String, dynamic>? ?? {};
      final (total, reserved, _) = _balances(snap);
      final newTotal = total + credits;

      tx.set(
          walletRef,
          {
            'id': uid,
            'total': newTotal,
            'reserved': reserved,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true));

      tx.set(_txns.doc(), {
        'uid': uid,
        'type': 'credit',
        'source': 'purchase',
        'amount': credits,
        'totalAfter': newTotal,
        'reservedAfter': reserved,
        'availableAfter': newTotal - reserved,
        'paymentId': paymentId,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> deductOrderPayment({
    required String uid,
    required String orderId,
    required double amount,
  }) async {
    final debitAmount = amount.ceil();
    if (debitAmount <= 0) return;

    final walletRef = _wallets.doc(uid);
    await _fs.runTransaction((tx) async {
      final snap =
          (await tx.get(walletRef)).data() as Map<String, dynamic>? ?? {};
      final (total, reserved, available) = _balances(snap);

      if (available < debitAmount) {
        throw Exception('Insufficient wallet balance');
      }

      final newTotal = total - debitAmount;
      tx.set(
          walletRef,
          {
            'total': newTotal,
            'reserved': reserved,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true));

      tx.set(_txns.doc(), {
        'uid': uid,
        'type': 'debit',
        'source': 'orderPayment',
        'amount': debitAmount,
        'totalAfter': newTotal,
        'reservedAfter': reserved,
        'availableAfter': newTotal - reserved,
        'referenceId': orderId,
        'description': 'Wallet payment for order',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // ── Add credits (admin / system) ──────────────────────────────────────────

  Future<void> addCredits({
    required String uid,
    required int amount,
    required TransactionSource source,
    String? description,
  }) async {
    final walletRef = _wallets.doc(uid);

    await _fs.runTransaction((tx) async {
      final snap =
          (await tx.get(walletRef)).data() as Map<String, dynamic>? ?? {};
      final (total, reserved, _) = _balances(snap);
      final newTotal = total + amount;

      tx.set(
          walletRef,
          {
            'id': uid,
            'total': newTotal,
            'reserved': reserved,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true));

      tx.set(_txns.doc(), {
        'uid': uid,
        'type': 'credit',
        'source': source.name,
        'amount': amount,
        'totalAfter': newTotal,
        'reservedAfter': reserved,
        'availableAfter': newTotal - reserved,
        'description': description,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // ── Read config ───────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> getConfig() async {
    final doc = await _config.doc('global').get();
    return doc.data() as Map<String, dynamic>? ?? {};
  }

  // Future<void> deductForOrder(
  //     {required String uid,
  //     required DeliveryType deliveryType,
  //     required double amount,
  //     required String orderId}) async {}

// ── Deduct for quick / scheduled delivery ────────────────────────────────

  Future<void> deductForDelivery({
    double? amount,
    required String uid,
    required String orderId,
    required DeliveryType deliveryType,
  }) async {
    final configDoc = await _config.doc('global').get();
    final data = configDoc.data() as Map<String, dynamic>?;
    final int cost = deliveryType == DeliveryType.quick
        ? (data?['quickDeliveryCost'] as num?)?.toInt() ?? 1
        : (data?['scheduleDeliveryCost'] as num?)?.toInt() ?? 1;
    if (cost <= 0) return;

    final walletRef = _wallets.doc(uid);
    await _fs.runTransaction((tx) async {
      final snap =
          (await tx.get(walletRef)).data() as Map<String, dynamic>? ?? {};
      final (total, reserved, available) = _balances(snap);

      if (available < cost) throw Exception('Insufficient wallet balance');

      final newTotal = total - cost;
      tx.set(
          walletRef,
          {
            'total': newTotal,
            'reserved': reserved,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true));

      final source = deliveryType == DeliveryType.quick
          ? 'quickDelivery'
          : 'scheduledDelivery';
      tx.set(_txns.doc(), {
        'uid': uid,
        'type': 'debit',
        'source': source,
        'amount': cost,
        'totalAfter': newTotal,
        'reservedAfter': reserved,
        'availableAfter': newTotal - reserved,
        'referenceId': orderId,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }
}
