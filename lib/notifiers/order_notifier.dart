import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:sure_wholesaler/core/constants/collections.dart';
import 'package:sure_wholesaler/firebase/order_firestore_ds.dart';
import 'package:sure_wholesaler/models/order_model.dart';
import 'package:sure_wholesaler/repositories/order_repository.dart';

/// Repository provider
final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  return OrderRepositoryImpl(OrderFirestoreDsImpl());
});

/// Main orders provider (AsyncNotifier)
final orderProvider = AsyncNotifierProvider<OrderNotifier, List<OrderModel>>(
  OrderNotifier.new,
);

/// Toggle: when true the Orders tab shows subscription orders only.
final showSubscriptionOrdersProvider = StateProvider<bool>((ref) => false);

/// Base list that respects the subscription toggle.
final _ordersBaseProvider = Provider<List<OrderModel>>((ref) {
  final orders = ref.watch(orderProvider).value ?? [];
  final showSub = ref.watch(showSubscriptionOrdersProvider);
  return showSub 
      ? orders.where((o) => o.isSubscriptionOrder).toList() 
      : orders.where((o) => !o.isSubscriptionOrder).toList();
});

/// Only regular (non-subscription) orders — used by the Orders tab.
final regularOrdersProvider = Provider<List<OrderModel>>((ref) {
  final orders = ref.watch(orderProvider).value ?? [];
  return orders.where((o) => !o.isSubscriptionOrder).toList();
});

final pendingOrdersProvider = Provider<List<OrderModel>>((ref) {
  final orders = ref.watch(_ordersBaseProvider);
  return orders.where((o) => o.isPending).toList();
});

final confirmedOrdersProvider = Provider<List<OrderModel>>((ref) {
  final orders = ref.watch(_ordersBaseProvider);
  // Include processing orders in the confirmed tab for better UX
  return orders.where((o) => o.isConfirmed || o.isProcessing).toList();
});

final processingOrdersProvider = Provider<List<OrderModel>>((ref) {
  final orders = ref.watch(_ordersBaseProvider);
  return orders.where((o) => o.isProcessing).toList();
});

final shippedOrdersProvider = Provider<List<OrderModel>>((ref) {
  final orders = ref.watch(_ordersBaseProvider);
  return orders.where((o) => o.isShipped || o.isOutForDelivery).toList();
});

final deliveredOrdersProvider = Provider<List<OrderModel>>((ref) {
  final orders = ref.watch(_ordersBaseProvider);
  return orders.where((o) => o.isDelivered).toList();
});

final cancelledOrdersProvider = Provider<List<OrderModel>>((ref) {
  final orders = ref.watch(_ordersBaseProvider);
  return orders.where((o) => o.isCancelled).toList();
});

final activeOrdersProvider = Provider<List<OrderModel>>((ref) {
  final orders = ref.watch(_ordersBaseProvider);
  return orders.where((o) => !o.isDelivered && !o.isCancelled).toList();
});

/// Real-time stream of orders created by the Cloud Function for a specific subscription.
final ordersForSubscriptionProvider = StreamProvider.family<List<OrderModel>, String>((ref, subscriptionId) {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) return const Stream.empty();

  return FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'vkart-store')
      .collection(Collections.orders)
      .where('subscriptionId', isEqualTo: subscriptionId)
      .where('userId', isEqualTo: uid)
      .snapshots()
      .map((snap) {
    final list = snap.docs.map((d) => OrderModel.fromMap(d.data(), d.id)).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  });
});

final orderByIdProvider = Provider.family<OrderModel?, String>((ref, orderId) {
  final orders = ref.watch(orderProvider).value ?? [];
  return orders.cast<OrderModel?>().firstWhere(
        (o) => o!.id == orderId,
        orElse: () => null,
      );
});

final orderByIdStreamProvider = StreamProvider.family<OrderModel?, String>((ref, orderId) {
  final repository = ref.read(orderRepositoryProvider);
  return repository.watchOrderById(orderId);
});

final orderCreatingProvider = StateProvider<bool>((ref) => false);

final orderStatusFilterProvider = StateProvider<String?>((ref) => null);

enum OrderDeliveryFilter { all, quick, scheduled }

final orderDeliveryFilterProvider = StateProvider<OrderDeliveryFilter>((ref) => OrderDeliveryFilter.all);

final filteredOrdersProvider = Provider<List<OrderModel>>((ref) {
  final orders = ref.watch(orderProvider).value ?? [];
  final statusFilter = ref.watch(orderStatusFilterProvider);

  if (statusFilter == null || statusFilter.isEmpty) {
    return orders;
  }

  return orders.where((o) => o.status == statusFilter).toList();
});

class OrderNotifier extends AsyncNotifier<List<OrderModel>> {
  @override
  Future<List<OrderModel>> build() async {
    final repository = ref.read(orderRepositoryProvider);

    // Initial load
    final initialOrders = await repository.getOrders().first;
    
    // Set up real-time stream
    repository.watchOrders().listen(
      (orders) {
        state = AsyncValue.data(orders);
      },
      onError: (error, stackTrace) {
        state = AsyncValue.error(error, stackTrace);
      },
    );

    return initialOrders;
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    final repository = ref.read(orderRepositoryProvider);
    state = await AsyncValue.guard(
      () => repository.getOrders().first,
    );
  }

  Future<String?> createOrder(OrderModel order) async {
    try {
      final repository = ref.read(orderRepositoryProvider);
      return await repository.createOrder(order);
    } catch (_) {
      return null;
    }
  }

  Future<bool> updateOrderStatus(String orderId, String status) async {
    try {
      final repository = ref.read(orderRepositoryProvider);
      return await repository.updateOrderStatus(orderId, status);
    } catch (_) {
      return false;
    }
  }

  Future<bool> cancelOrder(String orderId) async {
    try {
      final repository = ref.read(orderRepositoryProvider);
      return await repository.cancelOrder(orderId);
    } catch (_) {
      return false;
    }
  }

  Future<OrderModel?> getOrderById(String orderId) async {
    final repository = ref.read(orderRepositoryProvider);
    return await repository.getOrderById(orderId).first;
  }

  Future<List<OrderModel>> getOrdersByStatus(String status) async {
    final repository = ref.read(orderRepositoryProvider);
    return await repository.getOrdersByStatus(status).first;
  }

  Future<String> generateOrderNumber() async {
    final repository = ref.read(orderRepositoryProvider);
    return await repository.generateOrderNumber();
  }
}
