import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

 
import 'package:sure_wholesaler/core/constants/collections.dart';

class CartDataPush {
  final FirebaseFirestore _firestore;

  CartDataPush({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'vkart-store');

  Future<void> clearCarts() async {
    final snapshot = await _firestore.collection(Collections.cart).get();
    if (snapshot.docs.isEmpty) return;

    final batch = _firestore.batch();
    for (final doc in snapshot.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
  }
}
