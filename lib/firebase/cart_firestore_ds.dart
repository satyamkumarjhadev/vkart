import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:sure_wholesaler/core/constants/collections.dart';
import 'package:sure_wholesaler/models/cart_model.dart';

abstract class CartFirestoreDs {
  Future<void> addToCart(CartItem cartItem);
  Future<void> removeFromCart(CartItem cartItem);
  Future<void> updateQuantity(CartItem cartItem);
  Future<bool> updateDeliveryType(CartItem cartItem);
  Future<void> updateWarehouseId(String? warehouseId);
  Future<void> incrementQuantity(CartItem cartItem);
  Future<void> decrementQuantity(CartItem cartItem);
  Future<void> clearCart();
  Stream<CartItemModel?> getCart();
}

class CartFirestoreDsImpl implements CartFirestoreDs {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  CartFirestoreDsImpl({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _firestore = firestore ?? FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'vkart-store'),
        _auth = auth ?? FirebaseAuth.instance;

  String? get _userId => _auth.currentUser?.uid;

  DocumentReference<Map<String, dynamic>>? get _cartRef {
    final uid = _userId;
    if (uid == null) return null;
    return _firestore.collection(Collections.cart).doc(uid);
  }

  /// Match a cart item by productId, packVariantId, and warehouseId
  bool _matchesItem(Map<String, dynamic> item, CartItem cartItem) {
    return item['productId'] == cartItem.productId &&
        (item['packVariantId'] ?? '') == cartItem.packVariantId &&
        (item['warehouseId'] ?? '') == cartItem.warehouseId;
  }

  @override
  Future<void> addToCart(CartItem cartItem) async {
    final cartRef = _cartRef;
    if (cartRef == null) {
      throw Exception('User not logged in');
    }

    final doc = await cartRef.get();

    if (kDebugMode) {
      if (kDebugMode == true) debugPrint(" inside firestore");
      if (kDebugMode == true) print(cartItem.toString());
    }

    if (!doc.exists) {
      // Create new cart with warehouse structure
      final warehouseItems = {
        cartItem.warehouseId: [cartItem.toMap()]
      };
      await cartRef.set({
        'userId': _userId,
        'warehouseId': cartItem.warehouseId,
        'warehouseItems': warehouseItems,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _logCartWrite('Added to cart', cartItem, createdCart: true);
    } else {
      // Update existing cart
      final data = doc.data()!;
      final warehouseItemsMap =
          Map<String, dynamic>.from(data['warehouseItems'] ?? {});

      // Get or create items list for this warehouse
      final warehouseItems = List<Map<String, dynamic>>.from(
          warehouseItemsMap[cartItem.warehouseId] ?? []);

      // Find existing item
      final existingIndex =
          warehouseItems.indexWhere((item) => _matchesItem(item, cartItem));

      if (existingIndex != -1) {
        warehouseItems[existingIndex]['quantity'] =
            (warehouseItems[existingIndex]['quantity'] as int) +
                cartItem.quantity;
        warehouseItems[existingIndex]['selectedDeliveryType'] =
            cartItem.selectedDeliveryType?.name;
        warehouseItems[existingIndex]['isSubscription'] =
            cartItem.isSubscription;
      } else {
        warehouseItems.add(cartItem.toMap());
      }

      warehouseItemsMap[cartItem.warehouseId] = warehouseItems;

      await cartRef.update({
        'warehouseId': cartItem.warehouseId,
        'warehouseItems': warehouseItemsMap,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _logCartWrite('Added to cart', cartItem, createdCart: false);
    }
  }

  void _logCartWrite(
    String action,
    CartItem cartItem, {
    required bool createdCart,
  }) {
    if (!kDebugMode) return;
    debugPrint(
      '[CartFirestore] $action in `${Collections.cart}` '
      '(createdCart: $createdCart, userId: ${_userId ?? 'unknown'}, '
      'productId: ${cartItem.productId}, variantId: ${cartItem.packVariantId}, '
      'warehouseId: ${cartItem.warehouseId}, quantity: ${cartItem.quantity}, '
      'deliveryType: ${cartItem.selectedDeliveryType?.name ?? 'null'}, '
      'subscription: ${cartItem.isSubscription})',
    );
  }

  @override
  Future<void> updateWarehouseId(String? warehouseId) async {
    final cartRef = _cartRef;
    if (cartRef == null) return;

    final doc = await cartRef.get();
    if (!doc.exists) {
      await cartRef.set({
        'userId': _userId,
        'warehouseId': warehouseId,
        'warehouseItems': const <String, dynamic>{},
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return;
    }

    await cartRef.update({
      'warehouseId': warehouseId,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> removeFromCart(CartItem cartItem) async {
    final cartRef = _cartRef;
    if (cartRef == null) return;

    final doc = await cartRef.get();
    if (!doc.exists) return;

    final data = doc.data()!;
    final warehouseItemsMap =
        Map<String, dynamic>.from(data['warehouseItems'] ?? {});

    final warehouseItems = List<Map<String, dynamic>>.from(
        warehouseItemsMap[cartItem.warehouseId] ?? []);
    warehouseItems.removeWhere((item) => _matchesItem(item, cartItem));

    if (warehouseItems.isEmpty) {
      warehouseItemsMap.remove(cartItem.warehouseId);
    } else {
      warehouseItemsMap[cartItem.warehouseId] = warehouseItems;
    }

    await cartRef.update({
      'warehouseItems': warehouseItemsMap,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<bool> updateDeliveryType(CartItem cartItem) async {
    final newType = cartItem.selectedDeliveryType;
    if (newType == null) return false;

    // Verify the inventory for this variant+warehouse supports the new type
    final inventorySnap = await _firestore
        .collection(Collections.inventories)
        .where('variantId', isEqualTo: cartItem.packVariantId)
        .where('warehouseId', isEqualTo: cartItem.warehouseId)
        .limit(1)
        .get();

    if (inventorySnap.docs.isEmpty) return false;

    final availableTypes = (inventorySnap.docs.first
                .data()['availableDeliveryTypes'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];

    if (!availableTypes.contains(newType.name)) return false;

    final cartRef = _cartRef;
    if (cartRef == null) return false;

    final doc = await cartRef.get();
    if (!doc.exists) return false;

    final data = doc.data()!;
    final warehouseItemsMap =
        Map<String, dynamic>.from(data['warehouseItems'] ?? {});

    final warehouseItems = List<Map<String, dynamic>>.from(
        warehouseItemsMap[cartItem.warehouseId] ?? []);
    final index =
        warehouseItems.indexWhere((item) => _matchesItem(item, cartItem));

    if (index == -1) return false;

    warehouseItems[index]['selectedDeliveryType'] = newType.name;
    warehouseItems[index]['isSubscription'] = cartItem.isSubscription;
    warehouseItemsMap[cartItem.warehouseId] = warehouseItems;

    await cartRef.update({
      'warehouseItems': warehouseItemsMap,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return true;
  }

  @override
  Future<void> updateQuantity(CartItem cartItem) async {
    if (cartItem.quantity <= 0) {
      await removeFromCart(cartItem);
      return;
    }

    final cartRef = _cartRef;
    if (cartRef == null) return;

    final doc = await cartRef.get();
    if (!doc.exists) return;

    final data = doc.data()!;
    final warehouseItemsMap =
        Map<String, dynamic>.from(data['warehouseItems'] ?? {});

    final warehouseItems = List<Map<String, dynamic>>.from(
        warehouseItemsMap[cartItem.warehouseId] ?? []);
    final index =
        warehouseItems.indexWhere((item) => _matchesItem(item, cartItem));

    if (index != -1) {
      warehouseItems[index]['quantity'] = cartItem.quantity;
      warehouseItemsMap[cartItem.warehouseId] = warehouseItems;

      await cartRef.update({
        'warehouseItems': warehouseItemsMap,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  @override
  Future<void> incrementQuantity(CartItem cartItem) async {
    final cartRef = _cartRef;
    if (cartRef == null) return;

    final doc = await cartRef.get();
    if (!doc.exists) return;

    final data = doc.data()!;
    final warehouseItemsMap =
        Map<String, dynamic>.from(data['warehouseItems'] ?? {});

    final warehouseItems = List<Map<String, dynamic>>.from(
        warehouseItemsMap[cartItem.warehouseId] ?? []);
    final index =
        warehouseItems.indexWhere((item) => _matchesItem(item, cartItem));

    if (index != -1) {
      warehouseItems[index]['quantity'] =
          (warehouseItems[index]['quantity'] as int) + 1;
      warehouseItemsMap[cartItem.warehouseId] = warehouseItems;

      await cartRef.update({
        'warehouseItems': warehouseItemsMap,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  @override
  Future<void> decrementQuantity(CartItem cartItem) async {
    final cartRef = _cartRef;
    if (cartRef == null) return;

    final doc = await cartRef.get();
    if (!doc.exists) return;

    final data = doc.data()!;
    final warehouseItemsMap =
        Map<String, dynamic>.from(data['warehouseItems'] ?? {});

    final warehouseItems = List<Map<String, dynamic>>.from(
        warehouseItemsMap[cartItem.warehouseId] ?? []);
    final index =
        warehouseItems.indexWhere((item) => _matchesItem(item, cartItem));

    if (index != -1) {
      final currentQty = warehouseItems[index]['quantity'] as int;

      if (currentQty <= 1) {
        warehouseItems.removeAt(index);
        if (warehouseItems.isEmpty) {
          warehouseItemsMap.remove(cartItem.warehouseId);
        } else {
          warehouseItemsMap[cartItem.warehouseId] = warehouseItems;
        }
      } else {
        warehouseItems[index]['quantity'] = currentQty - 1;
        warehouseItemsMap[cartItem.warehouseId] = warehouseItems;
      }

      await cartRef.update({
        'warehouseItems': warehouseItemsMap,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  @override
  Future<void> clearCart() async {
    final cartRef = _cartRef;
    if (cartRef == null) return;

    final doc = await cartRef.get();
    if (doc.exists) {
      await cartRef.update({
        'warehouseItems': {},
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  @override
  Stream<CartItemModel?> getCart() {
    final cartRef = _cartRef;
    final userId = _userId;

    if (cartRef == null || userId == null) {
      // Return empty stream if user not logged in
      return Stream.value(null);
    }

    return cartRef.snapshots().map((snapshot) {
      if (!snapshot.exists || snapshot.data() == null) {
        return null;
      }

      return CartItemModel.fromFirestore(snapshot);
    });
  }
}
