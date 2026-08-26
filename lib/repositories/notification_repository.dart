import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

import '../core/constants/collections.dart';
import '../models/app_notification_model.dart';

abstract class NotificationRepository {
  Future<void> createNotification(AppNotificationModel notification);

  Future<List<AppNotificationModel>> getNotifications({
    String? userId,
    String? deliveryAgentId,
    String? adminId,
  });

  Stream<List<AppNotificationModel>> watchNotifications({
    String? userId,
    String? deliveryAgentId,
    String? adminId,
  });

  Future<void> markAsRead(String notificationId);

  Future<void> markAllAsRead({
    String? userId,
    String? deliveryAgentId,
    String? adminId,
  });
}

class NotificationRepositoryImpl implements NotificationRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instanceFor(
    app: Firebase.app(),
    databaseId: 'vkart-store',
  );

  CollectionReference<Map<String, dynamic>> get _collection =>
      _firestore.collection(Collections.notifications);

  Query<Map<String, dynamic>> _query({
    String? userId,
    String? deliveryAgentId,
    String? adminId,
  }) {
    if (userId != null) {
      return _collection.where('userId', isEqualTo: userId);
    }
    if (deliveryAgentId != null) {
      return _collection.where('deliveryAgentId', isEqualTo: deliveryAgentId);
    }
    if (adminId != null) {
      return _collection.where('adminId', isEqualTo: adminId);
    }
    throw Exception('Target id required');
  }

  @override
  Future<void> createNotification(AppNotificationModel notification) async {
    await _collection.add(notification.toFirestore());
  }

  @override
  Future<List<AppNotificationModel>> getNotifications({
    String? userId,
    String? deliveryAgentId,
    String? adminId,
  }) async {
    final snap = await _query(
      userId: userId,
      deliveryAgentId: deliveryAgentId,
      adminId: adminId,
    ).orderBy('createdAt', descending: true).get();

    return snap.docs.map((d) => AppNotificationModel.fromFirestore(d)).toList();
  }

  @override
  Stream<List<AppNotificationModel>> watchNotifications({
    String? userId,
    String? deliveryAgentId,
    String? adminId,
  }) {
    return _query(
      userId: userId,
      deliveryAgentId: deliveryAgentId,
      adminId: adminId,
    ).orderBy('createdAt', descending: true).snapshots().map(
          (snap) => snap.docs
              .map((d) => AppNotificationModel.fromFirestore(d))
              .toList(),
        );
  }

  @override
  Future<void> markAsRead(String notificationId) async {
    await _collection.doc(notificationId).update({'isRead': true});
  }

  @override
  Future<void> markAllAsRead({
    String? userId,
    String? deliveryAgentId,
    String? adminId,
  }) async {
    final batch = _firestore.batch();

    final snap = await _query(
      userId: userId,
      deliveryAgentId: deliveryAgentId,
      adminId: adminId,
    ).where('isRead', isEqualTo: false).get();

    for (final doc in snap.docs) {
      batch.update(doc.reference, {'isRead': true});
    }

    await batch.commit();
  }
}
