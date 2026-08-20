import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:sure_wholesaler/core/constants/app_status.dart';
import 'package:sure_wholesaler/core/constants/collections.dart';
import 'package:sure_wholesaler/models/order_model.dart';

abstract class OrderFirestoreDs {
  /// Create a new order and return document ID
  Future<String> createOrder(OrderModel orderData);

  /// Get order by ID
  Stream<Map<String, dynamic>?> getOrderById(String orderId);

  /// Get all orders for a user
  Stream<List<Map<String, dynamic>>> getOrdersByUser(String userId);

  /// Get orders with a specific status
  Stream<List<Map<String, dynamic>>> getOrdersByStatus(String userId, String status);

  /// Update order status to cancel order
  Future<bool> updateOrderStatus(String orderId, String status);

  /// Update order data
  Future<bool> updateOrder(String orderId, Map<String, dynamic> data);

  /// Watch order by ID (real-time updates)
  Stream<Map<String, dynamic>?> watchOrderById(String orderId);

  /// Watch orders for a user (real-time updates)
  Stream<List<Map<String, dynamic>>> watchOrdersByUser(String userId);

  /// Cancel an order
  Future<bool> cancelOrder(String orderId);

  /// Get current authenticated user ID
  String? getCurrentUserId();

  /// Generate unique order number
  Future<String> generateOrderNumber();
}

class OrderFirestoreDsImpl implements OrderFirestoreDs {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final String _collectionName = Collections.orders;

  OrderFirestoreDsImpl({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _firestore = firestore ?? FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'vkart-store'),
        _auth = auth ?? FirebaseAuth.instance;

  CollectionReference get _orderCollection => _firestore.collection(_collectionName);
  @override
  Future<String> createOrder(OrderModel orderData) async {
    try {
      if (kDebugMode == true) print(orderData.toString());

      final userId = getCurrentUserId();
      if (userId == null) {
        throw Exception('User not authenticated to create an order.');
      }

      // Collect unique variant IDs from order
      final variantIds = <String>[];
      for (final entry in orderData.productDetails.entries) {
        final packVariantId = entry.value.packVariantId;
        if (packVariantId.isNotEmpty && !variantIds.contains(packVariantId)) {
          variantIds.add(packVariantId);
        }
      }

      // Attempt to prefetch inventories: warehouse-specific first, then global
      final Map<String, DocumentSnapshot<Map<String, dynamic>>> warehouseInventoryDocs = {};
      final Map<String, DocumentSnapshot<Map<String, dynamic>>> globalInventoryDocs = {};

      if (variantIds.isNotEmpty) {
        try {
          if (orderData.warehouseId.isNotEmpty) {
            final invQuery = await _firestore
                .collection(Collections.inventories)
                .where('variantId', whereIn: variantIds)
                .where('warehouseId', isEqualTo: orderData.warehouseId)
                .get();
            for (final d in invQuery.docs) {
              final data = d.data();
              final vid = data['variantId']?.toString() ?? '';
              if (vid.isNotEmpty) warehouseInventoryDocs[vid] = d;
            }
          }
        } catch (_) {}

        try {
          final invQueryGlobal = await _firestore.collection(Collections.inventories).where('variantId', whereIn: variantIds).get();
          for (final d in invQueryGlobal.docs) {
            final data = d.data();
            final vid = data['variantId']?.toString() ?? '';
            if (vid.isNotEmpty && !warehouseInventoryDocs.containsKey(vid)) {
              globalInventoryDocs[vid] = d;
            }
          }
        } catch (_) {}
      }

      final orderRef = _firestore.collection(Collections.orders).doc();

      await _firestore.runTransaction((transaction) async {
        for (final entry in orderData.productDetails.entries) {
          final detail = entry.value;
          final packVariantId = detail.packVariantId;
          if (packVariantId.isEmpty) continue;

          // Prefer warehouse inventory, then global inventory, then variant doc
          DocumentSnapshot<Map<String, dynamic>>? chosenInv;
          if (warehouseInventoryDocs.containsKey(packVariantId)) {
            chosenInv = warehouseInventoryDocs[packVariantId];
          } else if (globalInventoryDocs.containsKey(packVariantId)) {
            chosenInv = globalInventoryDocs[packVariantId];
          }

          if (chosenInv != null) {
            final invRef = chosenInv.reference;
            final invSnap = await transaction.get(invRef);
            if (!invSnap.exists) {
              throw Exception('Inventory record for "${packVariantId}" not found.');
            }
            final invData = invSnap.data() ?? <String, dynamic>{};
            final invStock = (invData['stock'] as num?)?.toInt() ?? 0;
            if (invStock < detail.quantity) {
              throw Exception(
                'Not enough stock for variant "${packVariantId}" in inventory. Available: $invStock packs, Requested: ${detail.quantity} packs',
              );
            }
            transaction.update(invRef, {'stock': invStock - detail.quantity});
          } else {
            final variantRef = _firestore.collection(Collections.variants).doc(packVariantId);
            final variantSnap = await transaction.get(variantRef);
            if (!variantSnap.exists) {
              throw Exception('Pack variant "${packVariantId}" not found.');
            }
            final variantData = variantSnap.data() as Map<String, dynamic>;
            final variantStock = (variantData['stock'] as num?)?.toInt() ?? 0;
            if (variantStock < detail.quantity) {
              throw Exception(
                'Not enough stock for variant "${packVariantId}". Available: $variantStock packs, Requested: ${detail.quantity} packs',
              );
            }
            transaction.update(variantRef, {'stock': variantStock - detail.quantity});
          }
        }

        final orderMap = orderData.toMap();
        orderMap['id'] = orderRef.id;
        orderMap['userId'] = userId;
        orderMap['createdAt'] = FieldValue.serverTimestamp();
        orderMap['updatedAt'] = FieldValue.serverTimestamp();
        transaction.set(orderRef, orderMap);
      });

      return orderRef.id;
    } catch (e) {
      throw Exception('Failed to create order: $e');
    }
  }

  @override
  Stream<Map<String, dynamic>?> getOrderById(String orderId) async* {
    try {
      final docSnapshot = await _orderCollection.doc(orderId).get();
      if (docSnapshot.exists) {
        final data = docSnapshot.data() as Map<String, dynamic>;
        data['id'] = docSnapshot.id;
        yield data;
      }
      yield null;
    } catch (e) {
      throw Exception('Failed to fetch order: $e');
    }
  }

  @override
  Stream<List<Map<String, dynamic>>> getOrdersByUser(String userId) async* {
    try {
      final querySnapshot = await _orderCollection.where('userId', isEqualTo: userId).orderBy('createdAt', descending: true).get();
      yield querySnapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      throw Exception('Failed to fetch user orders: $e');
    }
  }

  @override
  Stream<List<Map<String, dynamic>>> getOrdersByStatus(String userId, String status) async* {
    try {
      final querySnapshot = await _orderCollection
          .where('userId', isEqualTo: userId)
          .where('status', isEqualTo: status)
          .orderBy('createdAt', descending: true)
          .get();
      yield querySnapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      throw Exception('Failed to fetch orders by status: $e');
    }
  }

  @override
  Future<bool> updateOrderStatus(String orderId, String status) async {
    try {
      await _orderCollection.doc(orderId).update({
        'status': status,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      throw Exception('Failed to update order status: $e');
    }
  }

  @override
  Future<bool> updateOrder(String orderId, Map<String, dynamic> data) async {
    try {
      data['updatedAt'] = FieldValue.serverTimestamp();
      await _orderCollection.doc(orderId).update(data);
      return true;
    } catch (e) {
      throw Exception('Failed to update order: $e');
    }
  }

  @override
  Stream<Map<String, dynamic>?> watchOrderById(String orderId) {
    try {
      return _orderCollection.doc(orderId).snapshots().map((snapshot) {
        if (snapshot.exists) {
          final data = snapshot.data() as Map<String, dynamic>;
          data['id'] = snapshot.id;
          return data;
        }
        return null;
      });
    } catch (e) {
      throw Exception('Failed to watch order: $e');
    }
  }

  @override
  Stream<List<Map<String, dynamic>>> watchOrdersByUser(String userId) {
    try {
      return _orderCollection.where('userId', isEqualTo: userId).orderBy('createdAt', descending: true).snapshots().map((snapshot) {
        return snapshot.docs.map((doc) {
          final data = doc.data() as Map<String, dynamic>;
          data['id'] = doc.id;
          return data;
        }).toList();
      });
    } catch (e) {
      throw Exception('Failed to watch user orders: $e');
    }
  }

  @override
  Future<bool> cancelOrder(String orderId) async {
    try {
      await _firestore.runTransaction((transaction) async {
        // 1. Get the order document
        final orderRef = _orderCollection.doc(orderId);
        final orderSnapshot = await transaction.get(orderRef);

        if (!orderSnapshot.exists) {
          throw Exception('Order with ID $orderId not found.');
        }

        final orderData = orderSnapshot.data() as Map<String, dynamic>;
        final orderWarehouseId = orderData['warehouseId'] as String? ?? '';

        // 2. Check if order is already cancelled
        final currentStatus = (orderData['status'] as String? ?? '').toLowerCase();
        if (currentStatus == OrderStatus.cancelled) {
          return; // No action needed
        }

        // 3. Restore stock to correct inventory (Warehouse or Global)
        if (orderData['productDetails'] != null && orderData['productDetails'] is Map) {
          final details = Map<String, dynamic>.from(orderData['productDetails']);

          for (final entry in details.entries) {
            final detail = Map<String, dynamic>.from(entry.value as Map);
            final qty = (detail['quantity'] as num?)?.toInt() ?? 1;
            final packVariantId = detail['packVariantId'] as String? ?? '';

            if (qty <= 0 || packVariantId.isEmpty) continue;

            // Try to find the warehouse inventory first
            QuerySnapshot<Map<String, dynamic>>? invQuery;
            if (orderWarehouseId.isNotEmpty) {
              invQuery = await _firestore
                  .collection(Collections.inventories)
                  .where('variantId', isEqualTo: packVariantId)
                  .where('warehouseId', isEqualTo: orderWarehouseId)
                  .limit(1)
                  .get();
            }

            if (invQuery != null && invQuery.docs.isNotEmpty) {
              final invRef = invQuery.docs.first.reference;
              final invSnap = await transaction.get(invRef);
              if (invSnap.exists) {
                final currentInvStock = (invSnap.data()?['stock'] as num?)?.toInt() ?? 0;
                transaction.update(invRef, {'stock': currentInvStock + qty});
                continue; // Restored to warehouse, skip variant doc
              }
            }

            // Fallback: Restore to global variant doc
            final variantRef = _firestore.collection(Collections.variants).doc(packVariantId);
            final variantSnap = await transaction.get(variantRef);

            if (variantSnap.exists) {
              final currentStock = ((variantSnap.data() as Map)['stock'] as num?)?.toInt() ?? 0;
              transaction.update(variantRef, {'stock': currentStock + qty});
            } else {
              if (kDebugMode == true) {
                debugPrint('Warning: Variant $packVariantId not found when cancelling order $orderId. Stock not restored.');
              }
            }
          }
        }

        // 4. Update the order status to 'cancelled'
        transaction.update(orderRef, {
          'status': OrderStatus.cancelled,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
      return true;
    } catch (e) {
      throw Exception('Failed to cancel order: $e');
    }
  }

  @override
  String? getCurrentUserId() {
    return _auth.currentUser?.uid;
  }

  @override
  Future<String> generateOrderNumber() async {
    try {
      // Generate order number based on timestamp and random suffix
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final random = timestamp % 10000;
      return 'ORD${timestamp.toString().substring(5)}$random';
    } catch (e) {
      throw Exception('Failed to generate order number: $e');
    }
  }
}
