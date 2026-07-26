import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:sure_wholesaler/core/constants/app_constants.dart';
import 'package:sure_wholesaler/core/constants/app_status.dart';
import 'package:sure_wholesaler/core/routing/app_routes.dart';
import 'package:sure_wholesaler/features/invoicePdfService/InvoicePdfService.dart';
import 'package:sure_wholesaler/features/wallet/providers/wallet_providers.dart';
import 'package:sure_wholesaler/models/delivery_model.dart';
import 'package:sure_wholesaler/models/warehouse_model.dart';
import 'package:sure_wholesaler/screens/cart/repeat_schedule_card.dart';
import 'package:sure_wholesaler/services/razorpay_helper.dart';
import 'package:sure_wholesaler/models/address_model.dart';
import 'package:sure_wholesaler/models/coupon_model.dart';
import 'package:sure_wholesaler/models/order_model.dart';
import 'package:sure_wholesaler/models/pack_variant_model.dart';
import 'package:sure_wholesaler/models/product_model.dart';
import 'package:sure_wholesaler/notifiers/cart_notifier.dart';
import 'package:sure_wholesaler/notifiers/coupon_notifier.dart';
import 'package:sure_wholesaler/notifiers/order_notifier.dart';
import 'package:sure_wholesaler/notifiers/subscription_notifier.dart';
import 'package:sure_wholesaler/models/subscription_model.dart';
import 'package:sure_wholesaler/models/order_summary_args.dart';
import 'package:sure_wholesaler/notifiers/product_notifier.dart';
import 'package:sure_wholesaler/notifiers/warehouse_notifier.dart';
import 'package:sure_wholesaler/services/whatsapp_api_service.dart';
import 'package:sure_wholesaler/utils/location_base_classes/location_utils.dart';
import 'package:sure_wholesaler/widgets/image_builder.dart';
import 'package:sure_wholesaler/widgets/app_loader.dart';

// ─── delivery calculation result ──────────────────────────────────────────────

class _DeliveryCalc {
  final double charge;
  final double distanceKm;
  final String model; // 'Fixed' | 'Distance-based' | 'Base rate' | 'Unknown'
  final double extraKm;

  const _DeliveryCalc({
    required this.charge,
    required this.distanceKm,
    required this.model,
    required this.extraKm,
  });

  static const unknown =
      _DeliveryCalc(charge: 0, distanceKm: 0, model: 'Unknown', extraKm: 0);
}

// ─── charge computation ────────────────────────────────────────────────────────

class _OrderCharges {
  final double subtotal;
  final double mrpDiscount;
  final double couponDiscount;
  final double deliveryFee;
  final bool deliveryFree;
  final double handlingFee;
  final double platformFee;
  final double gstAmount;
  final double gatewayFee;
  final double total;

  const _OrderCharges({
    required this.subtotal,
    required this.mrpDiscount,
    required this.couponDiscount,
    required this.deliveryFee,
    required this.deliveryFree,
    required this.handlingFee,
    required this.platformFee,
    required this.gstAmount,
    required this.gatewayFee,
    required this.total,
  });

  static _OrderCharges compute({
    required double totalMrp,
    required double totalSellingPrice,
    required double couponSavings,
    required _DeliveryCalc delivery,
    required DeliveryChargeProfile deliveryConfig,
    required WarehouseTaxConfig taxConfig,
    required String paymentMethod,
  }) {
    final mrpDiscount =
        (totalMrp - totalSellingPrice).clamp(0.0, double.infinity);
    final deliveryFree = deliveryConfig.freeDeliveryThreshold > 0 &&
        totalSellingPrice >= deliveryConfig.freeDeliveryThreshold;
    final deliveryFee = deliveryFree ? 0.0 : delivery.charge;
    final gstBase =
        (totalSellingPrice - couponSavings).clamp(0.0, double.infinity);
    final gstAmount = taxConfig.gstPercentage > 0
        ? gstBase * taxConfig.gstPercentage / 100
        : 0.0;
    final gatewayFee = paymentMethod != PaymentMethod.cod
        ? taxConfig.paymentGatewayChargePercentage
        : 0.0;
    final total = (totalSellingPrice -
            couponSavings +
            deliveryFee +
            taxConfig.handlingCharge +
            taxConfig.platformCharge +
            gstAmount +
            gatewayFee)
        .clamp(0.0, double.infinity);

    return _OrderCharges(
      subtotal: totalSellingPrice,
      mrpDiscount: mrpDiscount,
      couponDiscount: couponSavings,
      deliveryFee: deliveryFee,
      deliveryFree: deliveryFree,
      handlingFee: taxConfig.handlingCharge,
      platformFee: taxConfig.platformCharge,
      gstAmount: gstAmount,
      gatewayFee: gatewayFee,
      total: total,
    );
  }
}

// ─── payment options ───────────────────────────────────────────────────────────

class _PaymentOption {
  final String id;
  final String label;
  final String subtitle;
  final IconData icon;
  const _PaymentOption(
      {required this.id,
      required this.label,
      required this.subtitle,
      required this.icon});
}

const _kPaymentMethods = [
  _PaymentOption(
    id: PaymentMethod.cod,
    label: 'Cash on Delivery',
    subtitle: 'Pay when your order arrives',
    icon: Icons.payments_outlined,
  ),
  _PaymentOption(
    id: PaymentMethod.online,
    label: 'Online Payment',
    subtitle: 'UPI · Cards · Net Banking',
    icon: Icons.account_balance_wallet_outlined,
  ),
  _PaymentOption(
    id: PaymentMethod.wallet,
    label: 'Wallet',
    subtitle: 'Pay using app wallet balance',
    icon: Icons.account_balance_wallet_outlined,
  ),
];

// ─── screen ────────────────────────────────────────────────────────────────────

class OrderSummaryScreen extends ConsumerStatefulWidget {
  final OrderSummaryArgs orderSummaryArgs;
  const OrderSummaryScreen({super.key, required this.orderSummaryArgs});

  @override
  ConsumerState<OrderSummaryScreen> createState() => _OrderSummaryScreenState();
}

class _OrderSummaryScreenState extends ConsumerState<OrderSummaryScreen> {
  bool _isPlacingOrder = false;
  bool _isSubscriptionPayment = false;
  bool _isConfigErrorDialogVisible = false;
  String _selectedPaymentMethod = PaymentMethod.cod;
  OrderModel? _pendingOnlineOrder;
  final _upiController = TextEditingController();
  final _couponController = TextEditingController();
  RazorPayHelper? _razorPay;

  _DeliveryCalc _deliveryCalc = _DeliveryCalc.unknown;
  bool _calculatingDelivery = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initDeliveryCharge());
    _razorPay = RazorPayHelper(
      onSuccess: (pId, oId, sig) => _handlePaymentSuccess(),
      onError: (err) => _handlePaymentError(err),
      onExternalWallet: (_) {},
    );
  }

  @override
  void dispose() {
    _upiController.dispose();
    _couponController.dispose();
    _razorPay?.dispose();
    super.dispose();
  }

  Future<void> _handlePaymentSuccess() async {
    if (!mounted) return;
    final pendingOrder = _pendingOnlineOrder;

    if (!_isSubscriptionPayment && pendingOrder?.id != null) {
      try {
        await ref.read(orderRepositoryProvider).updateOrder(
              pendingOrder!.id!,
              pendingOrder.copyWith(paymentStatus: PaymentStatus.paid),
            );
      } catch (e) {
        if (kDebugMode) debugPrint('Failed to update payment status: $e');
      }
    }

    _pendingOnlineOrder = null;
    if (_isSubscriptionPayment) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Subscription submitted! It will be activated after verification.'),
          duration: Duration(seconds: 4),
        ),
      );
    }
    _clearCartAndNavigate();
  }

  void _handlePaymentError(String error) {
    if (!mounted) return;
    setState(() => _isPlacingOrder = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text("Payment failed: $error")));
  }

  void _clearCartAndNavigate() {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Order placed successfully!")));
    context.go(AppRoutes.home);
  }

  Future<void> _sendOrderBillToWhatsApp(OrderModel order) async {
    if (!WhatsappApiService.isConfigured) {
      if (kDebugMode) {
        debugPrint('WhatsApp bill sending skipped: API not configured.');
      }
      return;
    }

    final customerPhone = order.user.mobileNo.trim();
    if (customerPhone.isEmpty) {
      if (kDebugMode) {
        debugPrint('WhatsApp bill sending skipped: customer phone missing.');
      }
      return;
    }

    try {
      final pdfFile = await OrderBillGenerator.savePdf(order);
      await WhatsappApiService.sendPdfBill(
        customerPhone: customerPhone,
        pdfFile: pdfFile,
        orderNumber: order.orderNumber,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Failed to send order bill on WhatsApp: $e');
      }
    }
  }

  void _onCouponTap(String code, double cartTotal, List<CouponModel> coupons) {
    final applied = ref.read(appliedCouponProvider);
    if (applied?.code == code) {
      ref.read(removeCouponProvider)();
      return;
    }
    final coupon = coupons.firstWhere((c) => c.code == code,
        orElse: () => CouponModel.empty());
    if (coupon.code.isEmpty) return;
    final reason = coupon.rejectReason(cartTotal, 0);
    if (reason == null) {
      ref.read(appliedCouponProvider.notifier).apply(coupon);
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(reason)));
    }
  }

  Warehouse? _resolveWarehouse(
      List<Warehouse> warehouses, String? warehouseId) {
    if (warehouses.isEmpty) return null;
    for (final warehouse in warehouses) {
      if (warehouse.id == warehouseId) return warehouse;
    }
    return warehouses.first;
  }

  Future<_DeliveryCalc> _calculateDelivery(
    Warehouse warehouse,
    DeliveryType deliveryType,
  ) async {
    final address = widget.orderSummaryArgs.deliveryAddress.address;
    final config = warehouse.deliveryProfileFor(deliveryType);

    if ((warehouse.id ?? '').isEmpty) {
      return _DeliveryCalc(
          charge: config.baseDeliveryCharge,
          distanceKm: 0,
          model: 'Base rate',
          extraKm: 0);
    }

    final distanceKm = await LocationUtils.distanceInKm(
      warehouse.latitude,
      warehouse.longitude,
      address.latitude,
      address.longitude,
    );

    final safeDistanceKm = distanceKm ?? 0;

    if (config.fixedDeliveryChargeForKm > 0 &&
        safeDistanceKm <= config.fixedDeliveryChargeForKm) {
      return _DeliveryCalc(
          charge: config.fixedDeliveryCharge,
          distanceKm: safeDistanceKm,
          model: 'Fixed',
          extraKm: 0);
    } else {
      return _DeliveryCalc(
          charge: config.baseDeliveryCharge +
              (safeDistanceKm * config.deliveryChargePerKm),
          distanceKm: safeDistanceKm,
          model: 'Distance-based',
          extraKm: 0);
    }
  }

  void _showConfigErrorDialog([String? message]) {
    if (!mounted || _isConfigErrorDialogVisible) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isConfigErrorDialogVisible) return;

      _isConfigErrorDialogVisible = true;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text("Configuration Error"),
          content: Text(message ??
              "Unable to fetch tax and delivery settings. Please try again later or contact support."),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                _isConfigErrorDialogVisible = false;
                context.pop();
              },
              child: const Text("Go Back"),
            ),
          ],
        ),
      ).then((_) {
        _isConfigErrorDialogVisible = false;
      });
    });
  }

  Future<void> _updateDeliveryCharge(Warehouse warehouse) async {
    if (!mounted) return;
    setState(() => _calculatingDelivery = true);
    try {
      final calc = await _calculateDelivery(
        warehouse,
        widget.orderSummaryArgs.deliveryType,
      );
      if (mounted) {
        setState(() {
          _deliveryCalc = calc;
        });
      }
    } catch (e) {
      debugPrint("Delivery calculation error: $e");
      _showConfigErrorDialog(
          "Failed to calculate delivery distance. Please check your internet.");
    } finally {
      if (mounted) {
        setState(() => _calculatingDelivery = false);
      }
    }
  }

  Future<void> _initDeliveryCharge() async {
    final warehouseId = widget.orderSummaryArgs.warehouseId;
    final warehouses = ref.read(warehouseProvider).value ?? [];
    final warehouse = _resolveWarehouse(warehouses, warehouseId);
    if (warehouse != null) {
      await _updateDeliveryCharge(warehouse);
    } else {
      setState(() => _calculatingDelivery = false);
    }
  }

  bool get _upiValid {
    if (_selectedPaymentMethod != 'UPI') return true;
    return RegExp(r'^[\w.\-]+@[\w.\-]+$').hasMatch(_upiController.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final address = widget.orderSummaryArgs.deliveryAddress;
    final products = widget.orderSummaryArgs.products;
    final cartAsync = ref.watch(cartProvider);
    final appliedCoupon = ref.watch(appliedCouponProvider);
    final availableCoupons = ref
        .watch(couponsStreamProvider)
        .maybeWhen(data: (c) => c, orElse: () => <CouponModel>[]);
    final walletConfig = ref.watch(creditConfigProvider).maybeWhen(
          data: (c) => c,
          orElse: () => null,
        );
    // Watch wallet balance so the stream is loaded before _placeOrder reads it
    final walletBalance =
        ref.watch(userWalletBalanceProvider(address.user.userId));

    ref.listen<AsyncValue<List<Warehouse>>>(warehouseProvider, (prev, next) {
      if (next.hasError) {
        setState(() => _calculatingDelivery = false);
        _showConfigErrorDialog("System configuration could not be loaded.");
      }
      next.whenData((warehouses) {
        final warehouse =
            _resolveWarehouse(warehouses, widget.orderSummaryArgs.warehouseId);
        if (warehouse != null) {
          _updateDeliveryCharge(warehouse);
        } else if (!next.isLoading) {
          _showConfigErrorDialog(
              "Warehouse configuration is missing in the database.");
        }
      });
    });

    ref.listen(selectedWarehousesProvider, (prev, next) {
      final warehouses = ref.read(warehouseProvider).value ?? [];
      final warehouse =
          _resolveWarehouse(warehouses, widget.orderSummaryArgs.warehouseId);
      if (warehouse != null) _updateDeliveryCharge(warehouse);
    });

    final warehouseAsync = ref.watch(warehouseProvider);
    final selectedDeliveryType = widget.orderSummaryArgs.deliveryType;
    final selectedIsSubscription = widget.orderSummaryArgs.isSubscription;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Order Summary"),
        centerTitle: true,
      ),
      body: cartAsync.when(
        loading: () => _loadingIndicator(scheme),
        error: (e, st) {
          print(e.toString());

          return Center(child: Text("Cart Error: $e"));
        },
        data: (cart) => warehouseAsync.when(
          loading: () => _loadingIndicator(scheme),
          error: (e, st) => Center(child: Text("Warehouse Error: $e")),
          data: (warehouses) {
            final warehouse = _resolveWarehouse(
              warehouses,
              widget.orderSummaryArgs.warehouseId,
            );
            if (warehouse == null) {
              return const Center(
                child: Text("Technical Error: Warehouse config missing."),
              );
            }
            final deliveryConfig =
                warehouse.deliveryProfileFor(selectedDeliveryType);
            final taxConfig = warehouse.taxConfig;
            final filteredCartItems = cart.items.where((item) {
              final itemDeliveryType =
                  item.selectedDeliveryType ?? DeliveryType.quick;
              return item.warehouseId == widget.orderSummaryArgs.warehouseId &&
                  itemDeliveryType == selectedDeliveryType &&
                  item.isSubscription == selectedIsSubscription;
            }).toList();

            double totalMrp = 0;
            double totalSellingPrice = 0;
            final productMap = {for (var p in products) p.id: p};
            for (var item in filteredCartItems) {
              final product = productMap[item.productId];
              if (product == null) continue;
              final variant = product.getPackVariant(item.packVariantId);
              final price = variant?.price ?? product.price;
              final mrp = variant?.mrp ?? product.mrp ?? price;
              totalSellingPrice += price * item.quantity;
              totalMrp += mrp * item.quantity;
            }

            final couponSavings = appliedCoupon != null
                ? appliedCoupon.calculateDiscount(totalSellingPrice)
                : 0.0;

            final charges = _OrderCharges.compute(
              totalMrp: totalMrp,
              totalSellingPrice: totalSellingPrice,
              couponSavings: couponSavings,
              delivery: _deliveryCalc,
              deliveryConfig: deliveryConfig,
              taxConfig: taxConfig,
              paymentMethod: _selectedPaymentMethod,
            );

            final deliveryType = selectedDeliveryType;
            final isSubscription = selectedIsSubscription;
            final walletDeduct = deliveryType == DeliveryType.quick
                ? (walletConfig?.quickDeliveryCost ?? 0)
                : 0;
            final walletEarn = deliveryType == DeliveryType.scheduled
                ? (walletConfig?.scheduleDeliveryBonus ?? 0)
                : 0;

            return Column(
              children: [
                if (_calculatingDelivery)
                  LinearProgressIndicator(minHeight: 2, color: scheme.primary),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    children: [
                      const SizedBox(height: 32),
                      _AppBarContent(
                        summary: widget.orderSummaryArgs,
                        deliveryType: deliveryType,
                        isSubscription: isSubscription,
                        address: address,
                      ),
                      const SizedBox(height: 14),
                      ...filteredCartItems.map((item) {
                        final p = productMap[item.productId];
                        if (p == null) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.all(5.0),
                          child: _ProductCard(p,
                              quantity: item.quantity,
                              variant: p.getPackVariant(item.packVariantId)),
                        );
                      }),
                      const SizedBox(height: 14),
                      _BillDetailsCard(
                        charges: charges,
                        delivery: _deliveryCalc,
                        deliveryConfig: deliveryConfig,
                        tax: taxConfig,
                        appliedCoupon: appliedCoupon,
                        walletDeduct: walletDeduct,
                        walletEarn: walletEarn,
                        paymentMethod: _selectedPaymentMethod,
                        calculatingDelivery: _calculatingDelivery,
                      ),
                      if (!selectedIsSubscription) ...[
                        const SizedBox(height: 14),
                        _PaymentCard(
                          selected: _selectedPaymentMethod,
                          totalAmount: charges.total,
                          requiredWalletAmount: charges.total + walletDeduct,
                          upiController: _upiController,
                          onChanged: (m) =>
                              setState(() => _selectedPaymentMethod = m),
                        ),
                      ],
                      const SizedBox(height: 14),
                    ],
                  ),
                ),
                _BottomBar(
                  charges: charges,
                  paymentMethod: _selectedPaymentMethod,
                  canPlace: !_calculatingDelivery && _upiValid,
                  isPlacingOrder: _isPlacingOrder,
                  couponWidget: _CouponCard(
                    couponController: _couponController,
                    availableCoupons: availableCoupons,
                    appliedCoupon: appliedCoupon,
                    cartTotal: totalSellingPrice,
                    onCouponTap: (code) =>
                        _onCouponTap(code, totalSellingPrice, availableCoupons),
                  ),
                  onPlaceOrder: () =>
                      _placeOrder(products, address, charges, walletBalance),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _loadingIndicator(ColorScheme scheme) {
    return Center(
      child: LoadingAnimationWidget.staggeredDotsWave(
          color: scheme.primary, size: 40),
    );
  }

  Future<void> _placeOrder(
    List<ProductModel> items,
    FullDeliveryAddress address,
    _OrderCharges charges,
    int walletBalance,
  ) async {
    if (_selectedPaymentMethod == 'UPI' && !_upiValid) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter a valid UPI ID')));
      return;
    }

    final warehouseId = widget.orderSummaryArgs.warehouseId;
    final warehouses = ref.read(warehouseProvider).value ?? [];
    final warehouse = _resolveWarehouse(warehouses, warehouseId);

    if (warehouse == null) {
      _showConfigErrorDialog();
      return;
    }

    final selectedDeliveryType = widget.orderSummaryArgs.deliveryType;
    final selectedDeliveryConfig =
        warehouse.deliveryProfileFor(selectedDeliveryType);
    final selectedDeliveryBoyConfig =
        warehouse.deliveryBoyProfileFor(selectedDeliveryType);
    final freshCalc = await _calculateDelivery(warehouse, selectedDeliveryType);
    final freshCharges = _OrderCharges.compute(
      totalMrp: charges.subtotal + charges.mrpDiscount,
      totalSellingPrice: charges.subtotal,
      couponSavings: charges.couponDiscount,
      delivery: freshCalc,
      deliveryConfig: selectedDeliveryConfig,
      taxConfig: warehouse.taxConfig,
      paymentMethod: _selectedPaymentMethod,
    );

    setState(() => _isPlacingOrder = true);

    try {
      final orderRepo = ref.read(orderRepositoryProvider);
      final orderNumber = await orderRepo.generateOrderNumber();
      final productMap = {for (var p in items) p.id: p};
      final currentCart = ref.read(cartProvider).value;
      if (currentCart == null) return;
      final selectedIsSubscription = widget.orderSummaryArgs.isSubscription;
      final filteredCartItems = currentCart.items.where((item) {
        final itemDeliveryType =
            item.selectedDeliveryType ?? DeliveryType.quick;
        return item.warehouseId == widget.orderSummaryArgs.warehouseId &&
            itemDeliveryType == selectedDeliveryType &&
            item.isSubscription == selectedIsSubscription;
      }).toList();

      final appliedCoupon = ref.read(appliedCouponProvider);
      final deliveryConfigSnapshot = DeliveryChargeProfile(
        deliveryTypeApplied: freshCalc.model,
        baseDeliveryCharge: selectedDeliveryConfig.baseDeliveryCharge,
        deliveryChargePerKm: selectedDeliveryConfig.deliveryChargePerKm,
        fixedDeliveryCharge: selectedDeliveryConfig.fixedDeliveryCharge,
        fixedDeliveryChargeForKm:
            selectedDeliveryConfig.fixedDeliveryChargeForKm,
        freeDeliveryThreshold: selectedDeliveryConfig.freeDeliveryThreshold,
        freeDeliveryDays: selectedDeliveryConfig.freeDeliveryDays,
      );
      final deliveryBoyConfigSnapshot = DeliveryBoyChargeProfile(
        baseDeliveryCharge: selectedDeliveryBoyConfig.baseDeliveryCharge,
        deliveryChargePerKm: selectedDeliveryBoyConfig.deliveryChargePerKm,
        fixedDeliveryCharge: selectedDeliveryBoyConfig.fixedDeliveryCharge,
        fixedDeliveryChargeForKm:
            selectedDeliveryBoyConfig.fixedDeliveryChargeForKm,
        deliveryCharge: freshCalc.charge,
        estimatedDeliveryBoyPayout: freshCalc.charge,
      );
      final deliveryType = selectedDeliveryType;

      final Map<String, OrderProductDetail> productDetails = {};
      for (var cartItem in filteredCartItems) {
        final product = productMap[cartItem.productId];
        if (product == null || product.id == null) continue;
        final variant = product.getPackVariant(cartItem.packVariantId);
        final price = variant?.price ?? product.price;
        final mrp = variant?.mrp ?? product.mrp;
        productDetails['${product.id}_${cartItem.packVariantId}'] =
            OrderProductDetail(
          finalAmount: price * cartItem.quantity,
          packVariantId: cartItem.packVariantId,
          packSize: variant?.packSize ?? 1,
          pricePerPack: price,
          mrpPerPack: mrp,
          quantity: cartItem.quantity,
        );
      }

      final paymentMethodValue = _selectedPaymentMethod;

      final snapshotWarehouseId = warehouse.id ?? warehouseId ?? '';

      // ── SUBSCRIPTION PATH ────────────────────────────────────────────────
      if (selectedIsSubscription) {
        final sub = SubscriptionModel(
          pauseReason: "",
          userId: address.user.userId,
          user: address.user,
          deliveryAddress: address.address,
          warehouseId: snapshotWarehouseId,
          products: items,
          productDetails: productDetails,
          repeatSchedule: widget.orderSummaryArgs.repeatSchedule!,
          subtotal: freshCharges.subtotal,
          discount: freshCharges.mrpDiscount + freshCharges.couponDiscount,
          deliveryCharge: freshCharges.deliveryFee,
          total: freshCharges.total,
          status: "active",
          appliedCouponCode: appliedCoupon?.code,
          deliveryConfig: deliveryConfigSnapshot,
          deliveryBoyConfig: deliveryBoyConfigSnapshot,
          taxConfig: warehouse.taxConfig,
        );

        if (_selectedPaymentMethod == PaymentMethod.cod ||
            _selectedPaymentMethod == PaymentMethod.wallet) {
          final balance = walletBalance;
          if (balance < freshCharges.total) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Insufficient wallet balance. You need ₹${freshCharges.total.toStringAsFixed(2)} but your balance is ₹${balance.toStringAsFixed(2)}.',
                  ),
                  action: SnackBarAction(
                    label: 'Add Money',
                    onPressed: () => context.push(AppRoutes.walletCredit),
                  ),
                ),
              );
            }
            setState(() => _isPlacingOrder = false);
            return;
          }
        }

        await ref
            .read(subscriptionNotifierProvider.notifier)
            .createSubscription(sub);

        // Clear subscription cart items
        final cartNotifier = ref.read(cartProvider.notifier);
        for (var item in filteredCartItems) {
          try {
            await cartNotifier.removeFromCart(item);
          } catch (_) {}
        }

        if (_selectedPaymentMethod == PaymentMethod.online) {
          setState(() {
            _isSubscriptionPayment = true;
            _isPlacingOrder = false;
          });
          _razorPay?.initiatePayment(
            amount: freshCharges.total,
            name: AppConfig.appName,
            description: 'Subscription – First Delivery',
            prefill: {
              'contact': address.user.mobileNo,
              'email': address.user.email,
            },
          );
          return; // navigation happens in _handlePaymentSuccess
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Subscription submitted! It will be activated after verification.',
              ),
              duration: Duration(seconds: 4),
            ),
          );
          _clearCartAndNavigate();
        }
        return;
      }

      // ── REGULAR ORDER PATH ───────────────────────────────────────────────
      final order = OrderModel(
        warehouseId: snapshotWarehouseId,
        userId: address.user.userId,
        deliveryType: deliveryType,
        repeatSchedule: widget.orderSummaryArgs.repeatSchedule,
        orderNumber: orderNumber,
        subtotal: freshCharges.subtotal,
        discount: freshCharges.mrpDiscount + freshCharges.couponDiscount,
        deliveryCharge: freshCharges.deliveryFee,
        total: freshCharges.total,
        status: OrderStatus.pending,
        paymentMethod: paymentMethodValue,
        paymentStatus: _selectedPaymentMethod == PaymentMethod.cod
            ? PaymentStatus.pending
            : PaymentStatus.awaitingPayment,
        user: address.user,
        deliveryAddress: address.address,
        products: items,
        productDetails: productDetails,
        appliedCouponCode: appliedCoupon?.code,
        deliveryConfig: deliveryConfigSnapshot,
        deliveryBoyConfig: deliveryBoyConfigSnapshot,
        taxConfig: warehouse.taxConfig,
      );

      final orderId = await orderRepo.createOrder(order);
      final persistedOrder = order.copyWith(id: orderId);
      await _sendOrderBillToWhatsApp(persistedOrder);

      if (_selectedPaymentMethod == PaymentMethod.online) {
        _pendingOnlineOrder = persistedOrder;
        _razorPay?.initiatePayment(
          amount: freshCharges.total,
          name: AppConfig.appName,
          description: "Order #${order.orderNumber}",
          prefill: {
            'contact': address.user.mobileNo,
            'email': address.user.email,
          },
        );
        // We wait for Razorpay success callback to navigate and clear cart
        return;
      }
      if (_selectedPaymentMethod == PaymentMethod.wallet) {
        final walletRepo = ref.read(walletUsageProvider);
        final balance = walletBalance;
        final walletConfig = ref.read(creditConfigProvider).value;
        final extraWalletCost = order.deliveryType == DeliveryType.quick
            ? (walletConfig?.quickDeliveryCost ?? 0)
            : 0;
        final requiredWalletAmount =
            freshCharges.total.ceil() + extraWalletCost;

        if (balance < requiredWalletAmount) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Insufficient wallet balance. You need ₹${requiredWalletAmount.toStringAsFixed(2)} but your balance is ₹${balance.toStringAsFixed(2)}.',
                ),
                action: SnackBarAction(
                  label: 'Add Money',
                  onPressed: () => context.push(AppRoutes.walletCredit),
                ),
              ),
            );
          }
          setState(() => _isPlacingOrder = false);
          return;
        }

        await walletRepo.deductOrderPayment(
          uid: address.user.userId,
          orderId: orderId,
          amount: freshCharges.total,
        );
        await orderRepo.updateOrder(
          orderId,
          persistedOrder.copyWith(paymentStatus: PaymentStatus.paid),
        );
      }

      try {
        final walletUsage = ref.read(walletUsageProvider);
        if (deliveryType == DeliveryType.quick) {
          await walletUsage.deductForDelivery(
              uid: address.user.userId,
              orderId: orderId,
              deliveryType: deliveryType);
        } else {
          await walletUsage.awardScheduledDeliveryBonus(
              uid: address.user.userId, orderId: orderId);
        }
      } catch (walletErr) {
        if (kDebugMode) debugPrint('Wallet op failed: $walletErr');
      }

      final cartNotifier = ref.read(cartProvider.notifier);
      for (var item in filteredCartItems) {
        try {
          await cartNotifier.removeFromCart(item);
        } catch (_) {}
      }

      _clearCartAndNavigate();
    } catch (e) {
      if (mounted) {
        if (kDebugMode) debugPrint(e.toString());
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("Failed to place order: $e")));
      }
    } finally {
      if (mounted) setState(() => _isPlacingOrder = false);
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// BILL DETAILS CARD
// ─────────────────────────────────────────────────────────────────────────────

class _BillDetailsCard extends StatelessWidget {
  final _OrderCharges charges;
  final _DeliveryCalc delivery;
  final DeliveryChargeProfile deliveryConfig;
  final WarehouseTaxConfig tax;
  final CouponModel? appliedCoupon;
  final int walletDeduct;
  final int walletEarn;
  final String paymentMethod;
  final bool calculatingDelivery;

  const _BillDetailsCard({
    required this.charges,
    required this.delivery,
    required this.deliveryConfig,
    required this.tax,
    required this.appliedCoupon,
    required this.walletDeduct,
    required this.walletEarn,
    required this.paymentMethod,
    required this.calculatingDelivery,
  });

  static String _f(double v) => "₹${v.toStringAsFixed(2)}";

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final totalSavings = charges.mrpDiscount + charges.couponDiscount;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // header
            Row(children: [
              Icon(Icons.receipt_long_outlined,
                  size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Text("Bill Details",
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
            ]),

            const SizedBox(height: 16),

            // ══ ITEMS ══════════════════════════════════════════════════════
            _sectionLabel(context, "ITEMS"),
            const SizedBox(height: 8),
            _row(context, "Items Subtotal (Selling Price)",
                _f(charges.subtotal)),
            if (charges.mrpDiscount > 0)
              _row(context, "MRP Discount", "−${_f(charges.mrpDiscount)}",
                  color: AppColors.success),
            if (charges.couponDiscount > 0)
              _row(
                context,
                appliedCoupon != null
                    ? "Coupon  (${appliedCoupon!.code})"
                    : "Coupon Savings",
                "−${_f(charges.couponDiscount)}",
                color: AppColors.success,
              ),

            const SizedBox(height: 12),
            const Divider(height: 1, thickness: 0.5),
            const SizedBox(height: 12),

            // ══ DELIVERY ═══════════════════════════════════════════════════
            _sectionLabel(context, "DELIVERY"),
            const SizedBox(height: 8),
            _deliverySection(context, scheme, theme),

            const SizedBox(height: 12),
            const Divider(height: 1, thickness: 0.5),
            const SizedBox(height: 12),

            // ══ TAXES & CHARGES ════════════════════════════════════════════
            _sectionLabel(context, "TAXES & CHARGES"),
            const SizedBox(height: 8),
            if (tax.platformCharge > 0)
              _row(context, "Platform Fee", _f(charges.platformFee)),
            if (tax.handlingCharge > 0)
              _row(context, "Handling Charge", _f(charges.handlingFee)),
            if (tax.gstPercentage > 0)
              _row(
                context,
                "GST (${tax.gstPercentage.toStringAsFixed(1)}% on goods)",
                _f(charges.gstAmount),
                hint:
                    "Applied on ${_f((charges.subtotal - charges.couponDiscount).clamp(0, double.infinity))}",
              ),
            if (charges.gatewayFee > 0)
              _row(
                context,
                "Payment Gateway Fee",
                _f(charges.gatewayFee),
                hint: "Applies for $paymentMethod payments",
              ),
            if (tax.platformCharge == 0 &&
                tax.handlingCharge == 0 &&
                tax.gstPercentage == 0 &&
                charges.gatewayFee == 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text("No additional charges",
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
              ),

            // ══ WALLET ═════════════════════════════════════════════════════
            if (walletDeduct > 0 || walletEarn > 0) ...[
              const SizedBox(height: 12),
              const Divider(height: 1, thickness: 0.5),
              const SizedBox(height: 12),
              _sectionLabel(context, "WALLET"),
              const SizedBox(height: 8),
              if (walletDeduct > 0)
                _row(context, "Credits Deducted (Quick Delivery)",
                    "−$walletDeduct pts",
                    color: AppColors.error),
              if (walletEarn > 0)
                _row(context, "Bonus Credits Earned (Scheduled)",
                    "+$walletEarn pts",
                    color: AppColors.success),
            ],

            const SizedBox(height: 16),
            Divider(color: scheme.outlineVariant, thickness: 1.5),
            const SizedBox(height: 10),

            // ── grand total ──────────────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text("Total Payable",
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold)),
                Text(_f(charges.total),
                    style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold, color: scheme.primary)),
              ],
            ),

            // ── savings banner ───────────────────────────────────────────
            if (totalSavings > 0) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: AppColors.success.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.savings_outlined,
                        size: 15, color: AppColors.success),
                    const SizedBox(width: 6),
                    Text(
                      "You're saving ${_f(totalSavings)} on this order!",
                      style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.successDark,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _deliverySection(
      BuildContext context, ColorScheme scheme, ThemeData theme) {
    if (calculatingDelivery) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            SizedBox(
              height: 14,
              child: AppLoader(strokeWidth: 1.5, color: scheme.primary),
            ),
            const SizedBox(width: 30),
            // Text("Calculating delivery charge…",
            //     style: theme.textTheme.bodySmall
            //         ?.copyWith(color: scheme.onSurfaceVariant)),
          ]),
        ),
      );
    }

    final isDistanceBased = delivery.model == 'Distance-based';
    final isFree = charges.deliveryFree;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // distance + model chips
        if (delivery.distanceKm > 0) ...[
          Wrap(spacing: 8, runSpacing: 6, children: [
            _chip(context,
                icon: Icons.route_outlined,
                label: "${delivery.distanceKm.toStringAsFixed(2)} km away"),
            _chip(context,
                icon: Icons.local_shipping_outlined, label: delivery.model),
          ]),
          const SizedBox(height: 10),
        ],

        // pricing rows
        if (delivery.model == 'Fixed')
          _row(
            context,
            "Fixed Rate (<= ${deliveryConfig.fixedDeliveryChargeForKm.toStringAsFixed(1)} km)",
            _f(deliveryConfig.fixedDeliveryCharge),
          ),
        if (isDistanceBased) ...[
          if (deliveryConfig.baseDeliveryCharge > 0)
            _row(context, "Base Delivery Charge",
                _f(deliveryConfig.baseDeliveryCharge)),
          if (delivery.distanceKm > 0 && deliveryConfig.deliveryChargePerKm > 0)
            _row(
              context,
              "Distance Charge (${delivery.distanceKm.toStringAsFixed(2)} km x ${_f(deliveryConfig.deliveryChargePerKm)}/km)",
              _f(delivery.distanceKm * deliveryConfig.deliveryChargePerKm),
            ),
        ],
        if (delivery.model == 'Base rate')
          _row(context, "Base Delivery Charge",
              _f(deliveryConfig.baseDeliveryCharge)),

        // free delivery banner
        if (isFree && deliveryConfig.freeDeliveryThreshold > 0) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(6),
              border:
                  Border.all(color: AppColors.success.withValues(alpha: 0.3)),
            ),
            child: Text(
              "Free delivery - order >= ${_f(deliveryConfig.freeDeliveryThreshold)}",
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.successDark, fontWeight: FontWeight.w600),
            ),
          ),
        ],

        const SizedBox(height: 6),
        _row(
          context,
          "Delivery Fee",
          isFree ? "FREE" : _f(charges.deliveryFee),
          color: isFree ? AppColors.success : null,
          isBold: true,
        ),
      ],
    );
  }

  Widget _sectionLabel(BuildContext context, String title) {
    final scheme = Theme.of(context).colorScheme;
    return Text(title,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: scheme.onSurfaceVariant,
            letterSpacing: 0.8));
  }

  Widget _row(BuildContext context, String label, String value,
      {Color? color, bool isBold = false, String? hint}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: isBold ? FontWeight.w600 : FontWeight.normal,
                      color: isBold ? null : scheme.onSurfaceVariant,
                    )),
              ),
              const SizedBox(width: 16),
              Text(value,
                  style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
                      color: color)),
            ],
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(hint,
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: scheme.onSurfaceVariant)),
            ),
        ],
      ),
    );
  }

  Widget _chip(BuildContext context,
      {required IconData icon, required String label}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: scheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant, fontWeight: FontWeight.w500)),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PAYMENT CARD
// ─────────────────────────────────────────────────────────────────────────────

class _PaymentCard extends ConsumerWidget {
  final String selected;
  final TextEditingController upiController;
  final double totalAmount;
  final double requiredWalletAmount;

  late String selectedOnlinePaymentMethod;
  final _formKey = GlobalKey<FormState>();
  // from key value

  final ValueChanged<String> onChanged;

  _PaymentCard(
      {required this.selected,
      required this.upiController,
      required this.totalAmount,
      required this.requiredWalletAmount,
      required this.onChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      surfaceTintColor: scheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.lock_outlined, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Text('Payment Method',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 4),
            Text('All transactions are encrypted & secure',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 14),
            ..._kPaymentMethods.map((m) => _PaymentTile(
                method: m,
                isSelected: selected == m.id,
                onTap: () {
                  if (m.id == PaymentMethod.wallet) {
                    final authUser = FirebaseAuth.instance.currentUser;
                    final balance =
                        ref.read(userWalletBalanceProvider(authUser!.uid));

                    if (balance < requiredWalletAmount.ceil()) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Insufficient wallet balance. You need ₹${totalAmount.toStringAsFixed(2)} but your balance is ₹${balance.toStringAsFixed(2)}.',
                          ),
                          action: SnackBarAction(
                            label: 'Add Money',
                            onPressed: () =>
                                context.push(AppRoutes.walletCredit),
                          ),
                        ),
                      );
                      return;
                    }

                    showDialog(
                      context: context,
                      builder: (context) {
                        final theme = Theme.of(context);
                        final scheme = theme.colorScheme;

                        return Dialog(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          elevation: 0,
                          backgroundColor: scheme.surface,
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Icon
                                Container(
                                  height: 72,
                                  width: 72,
                                  decoration: BoxDecoration(
                                    color: scheme.primary.withOpacity(0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.account_balance_wallet_rounded,
                                    size: 36,
                                    color: scheme.primary,
                                  ),
                                ),

                                const SizedBox(height: 20),

                                // Title
                                Text(
                                  "Confirm Wallet Payment",
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.center,
                                ),

                                const SizedBox(height: 12),

                                // Description
                                RichText(
                                  textAlign: TextAlign.center,
                                  text: TextSpan(
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      height: 1.5,
                                    ),
                                    children: [
                                      const TextSpan(
                                        text: "You are about to pay ",
                                      ),
                                      TextSpan(
                                        text:
                                            "₹${totalAmount.toStringAsFixed(2)}",
                                        style: TextStyle(
                                          color: scheme.primary,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                      const TextSpan(
                                        text: " using your wallet balance.",
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 28),

                                // Buttons
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: () => Navigator.pop(context),
                                        style: OutlinedButton.styleFrom(
                                          minimumSize:
                                              const Size.fromHeight(52),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(16),
                                          ),
                                        ),
                                        child: const Text("Cancel"),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: FilledButton(
                                        onPressed: () {
                                          Navigator.pop(context);
                                          onChanged(m.id);
                                        },
                                        style: FilledButton.styleFrom(
                                          minimumSize:
                                              const Size.fromHeight(52),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(16),
                                          ),
                                        ),
                                        child: const Text("Confirm"),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                    return;
                  }
                  onChanged(m.id);
                })),
          ],
        ),
      ),
    );
  }
}

class __BuildQrView extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ImageBuilder(
      image: const AssetImage("assets/images/upi_logo.png"),
      fit: BoxFit.cover,
      height: 200,
      width: 200,
      borderRadius: 20,
    );
  }
}

class _PaymentTile extends StatelessWidget {
  final _PaymentOption method;
  final bool isSelected;
  final VoidCallback onTap;

  const _PaymentTile(
      {required this.method, required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isSelected
            ? scheme.primary.withValues(alpha: 0.06)
            : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: isSelected ? scheme.primary : scheme.outlineVariant,
            width: isSelected ? 1.8 : 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isSelected
                    ? scheme.primary.withValues(alpha: 0.12)
                    : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(method.icon,
                  size: 22,
                  color: isSelected ? scheme.primary : scheme.onSurfaceVariant),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(method.label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: isSelected ? scheme.primary : null)),
                  const SizedBox(height: 2),
                  Text(method.subtitle,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: isSelected
                  ? Icon(Icons.check_circle,
                      key: const ValueKey('c'), color: scheme.primary, size: 22)
                  : Icon(Icons.radio_button_unchecked,
                      key: const ValueKey('u'),
                      color: scheme.outlineVariant,
                      size: 22),
            ),
          ]),
        ),
      ),
    );
  }
}

class _UpiInput extends StatelessWidget {
  final TextEditingController controller;
  const _UpiInput({required this.controller});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.done,
      decoration: InputDecoration(
        labelText: 'UPI ID',
        hintText: 'yourname@upi',
        prefixIcon: const Icon(Icons.alternate_email, size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.primary, width: 1.8),
        ),
        helperText: 'e.g. name@okicici · name@ybl · name@paytm',
      ),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (v) {
        final val = v?.trim() ?? '';
        if (val.isEmpty) return 'UPI ID is required';
        if (!RegExp(r'^[\w.\-]+@[\w.\-]+$').hasMatch(val)) {
          return 'Enter a valid UPI ID (e.g. name@upi)';
        }
        return null;
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// BOTTOM BAR
// ─────────────────────────────────────────────────────────────────────────────

class _BottomBar extends StatelessWidget {
  final _OrderCharges charges;
  final String paymentMethod;
  final bool canPlace;
  final VoidCallback onPlaceOrder;
  final bool isPlacingOrder;
  final Widget couponWidget;

  const _BottomBar({
    required this.charges,
    required this.paymentMethod,
    required this.canPlace,
    required this.onPlaceOrder,
    required this.isPlacingOrder,
    required this.couponWidget,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final label = switch (paymentMethod) {
      PaymentMethod.cod => 'COD',
      PaymentMethod.online => 'ONLINE',
      PaymentMethod.wallet => 'WALLET',
      _ => paymentMethod,
    };

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        boxShadow: [
          BoxShadow(
              color: scheme.shadow.withValues(alpha: 0.1),
              blurRadius: 10,
              offset: const Offset(0, -5))
        ],
      ),
      child: Column(
        children: [
          couponWidget,
          Padding(
            padding: const EdgeInsets.all(15.0),
            child: Row(children: [
              SizedBox(
                width: 20.w,
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Total Payable", style: theme.textTheme.labelSmall),
                  Text("₹${charges.total.toStringAsFixed(2)}",
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold)),
                ],
              ),
              const Spacer(),
              FilledButton(
                onPressed: (isPlacingOrder || !canPlace) ? null : onPlaceOrder,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(140, 48),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: isPlacingOrder
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: AppLoader(strokeWidth: 2, color: Colors.white))
                    : Text(
                        paymentMethod == PaymentMethod.cod
                            ? 'Place Order'
                            : 'Pay Now',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15)),
              ),
              SizedBox(
                width: 20.w,
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

class _AppBarContent extends StatelessWidget {
  final OrderSummaryArgs summary;
  final DeliveryType deliveryType;
  final bool isSubscription;
  final FullDeliveryAddress address;

  const _AppBarContent({
    required this.summary,
    required this.deliveryType,
    required this.isSubscription,
    required this.address,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (label, eta, icon) = switch (deliveryType) {
      DeliveryType.quick => (
          isSubscription ? 'Quick Subscription' : 'Quick Delivery',
          'Arrives in ~10 minutes',
          Icons.flash_on
        ),
      DeliveryType.scheduled => (
          isSubscription ? 'Scheduled Subscription' : 'Scheduled Delivery',
          'Choose delivery time',
          Icons.schedule
        ),
    };

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border:
                Border.all(color: theme.dividerColor.withValues(alpha: 0.08)),
          ),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: deliveryType.color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: deliveryType.color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(eta,
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 2),
                  Text("Review your order before placing it",
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),

// if Scheduled deliver  then show this widget to show recurring  schdule
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: deliveryType.color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(label,
                  style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600, color: deliveryType.color)),
            ),
          ]),
        ),
        SizedBox(
          height: 10.h,
        ),
        if (summary.repeatSchedule != null)
          RepeatScheduleCard(schedule: summary.repeatSchedule!),
        _DeliveryAddressCard(address),
      ],
    );
  }
}

class _DeliveryAddressCard extends StatelessWidget {
  final FullDeliveryAddress address;
  const _DeliveryAddressCard(this.address);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.location_on_outlined,
                color: scheme.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Deliver to",
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 4),
                Text(address.user.userName,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(address.address.fullAddress(),
                    style: theme.textTheme.bodySmall),
                const SizedBox(height: 4),
                Row(children: [
                  Icon(Icons.phone_outlined,
                      size: 13, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Text(address.user.mobileNo, style: theme.textTheme.bodySmall),
                ]),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final ProductModel product;
  final int quantity;
  final PackVariant? variant;

  const _ProductCard(this.product, {required this.quantity, this.variant});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final price = variant?.price ?? product.price;
    final mrp = variant?.mrp ?? product.mrp;
    final packLabel =
        variant != null ? 'Pack of ${variant!.packSize}' : product.unit;
    final lineTotal = price * quantity;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          )
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              height: 70,
              width: 70,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: scheme.surfaceContainerHighest,
              ),
              child: product.imageUrls.isNotEmpty
                  ? ImageBuilder(
                      url: product.imageUrls.first,
                      width: 70,
                      height: 70,
                      fit: BoxFit.cover,
                    )
                  : Icon(Icons.image_not_supported,
                      color: scheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge
                        ?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(packLabel, style: theme.textTheme.bodySmall),
                const SizedBox(height: 2),
                Text("Qty: $quantity  ·  ₹${price.toStringAsFixed(2)} each",
                    style: theme.textTheme.bodySmall),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text("Item Total",
                            style: theme.textTheme.labelSmall
                                ?.copyWith(fontWeight: FontWeight.bold)),
                        Text("₹${lineTotal.toStringAsFixed(2)}",
                            style: theme.textTheme.labelSmall
                                ?.copyWith(fontWeight: FontWeight.bold)),
                      ],
                    ),
                    if (mrp != null && (mrp * quantity) > lineTotal)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text("MRP",
                                style: theme.textTheme.labelSmall
                                    ?.copyWith(color: scheme.onSurfaceVariant)),
                            Text("₹${(mrp * quantity).toStringAsFixed(2)}",
                                style: theme.textTheme.labelSmall?.copyWith(
                                    decoration: TextDecoration.lineThrough,
                                    color: scheme.onSurfaceVariant)),
                          ],
                        ),
                      ),
                  ]),
                ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

class _CouponCard extends StatelessWidget {
  final List<CouponModel> availableCoupons;
  final CouponModel? appliedCoupon;
  final double cartTotal;
  final TextEditingController couponController;
  final void Function(String) onCouponTap;

  const _CouponCard({
    required this.couponController,
    required this.availableCoupons,
    required this.appliedCoupon,
    required this.cartTotal,
    required this.onCouponTap,
  });

  Future<void> _showBottomSheet(BuildContext context) async {
    final theme = Theme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
          left: 16,
          right: 16,
          top: 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text("Enter Coupon Code",
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            TextField(
              controller: couponController,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                hintText: 'e.g. ECO50',
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () => couponController.clear(),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Cancel')),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () {
                    final code = couponController.text.trim().toUpperCase();
                    Navigator.of(ctx).pop();
                    if (code.isNotEmpty) onCouponTap(code);
                  },
                  child: const Text('Apply'),
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isApplied = appliedCoupon != null;

    return Card(
      surfaceTintColor: scheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: isApplied
            ? null
            : () => _showBottomSheet(
                  context,
                ),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            Icon(Icons.local_offer_outlined,
                color: isApplied ? AppColors.success : scheme.primary,
                size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: isApplied
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${appliedCoupon!.code} applied',
                            style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.successDark)),
                        Text(
                            'Saving ₹${appliedCoupon!.calculateDiscount(cartTotal).toStringAsFixed(2)}',
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: AppColors.success)),
                      ],
                    )
                  : Text('Have a coupon code?',
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: scheme.onSurfaceVariant)),
            ),
            if (isApplied)
              IconButton(
                icon: const Icon(Icons.close, size: 18),
                color: scheme.onSurfaceVariant,
                onPressed: () => onCouponTap(appliedCoupon!.code),
                visualDensity: VisualDensity.compact,
              )
            else
              Text('Apply',
                  style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.primary, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}

// ─── delivery calculation result ──────────────────────────────────────────────

// class _DeliveryCalc {
//   final double charge;
//   final double distanceKm;
//   final String model; // 'Fixed' | 'Distance-based' | 'Base rate' | 'Unknown'
//   final double extraKm;

//   const _DeliveryCalc({
//     required this.charge,
//     required this.distanceKm,
//     required this.model,
//     required this.extraKm,
//   });

//   static const unknown =
//       _DeliveryCalc(charge: 0, distanceKm: 0, model: 'Unknown', extraKm: 0);
// }

// // ─── charge computation ────────────────────────────────────────────────────────

// class _OrderCharges {
//   final double totalMrp;
//   final double subtotal;
//   final double mrpDiscount;
//   final double couponDiscount;
//   final double deliveryFee;
//   final bool deliveryFree;
//   final double handlingFee;
//   final double platformFee;
//   final double gstAmount;
//   final double gatewayFee;
//   final double total;

//   const _OrderCharges({
//     required this.totalMrp,
//     required this.subtotal,
//     required this.mrpDiscount,
//     required this.couponDiscount,
//     required this.deliveryFee,
//     required this.deliveryFree,
//     required this.handlingFee,
//     required this.platformFee,
//     required this.gstAmount,
//     required this.gatewayFee,
//     required this.total,
//   });

//   static _OrderCharges compute({
//     required double totalMrp,
//     required double totalSellingPrice,
//     required double couponSavings,
//     required _DeliveryCalc delivery,
//     required DeliveryChargeProfile deliveryConfig,
//     required WarehouseTaxConfig taxConfig,
//     required String paymentMethod,
//   }) {
//     final mrpDiscount =
//         (totalMrp - totalSellingPrice).clamp(0.0, double.infinity);
//     final deliveryFree = deliveryConfig.freeDeliveryThreshold > 0 &&
//         totalSellingPrice >= deliveryConfig.freeDeliveryThreshold;
//     final deliveryFee = deliveryFree ? 0.0 : delivery.charge;

//     // Subtotal after coupon discount
//     final netProductAmount =
//         (totalSellingPrice - couponSavings).clamp(0.0, double.infinity);

//     // Intermediate total before tax
//     final taxableAmount = netProductAmount +
//         deliveryFee +
//         taxConfig.handlingCharge +
//         taxConfig.platformCharge;

//     // GST on the entire taxable amount
//     final gstAmount = taxConfig.gstPercentage > 0
//         ? taxableAmount * taxConfig.gstPercentage / 100
//         : 0.0;

//     // Subtotal including GST
//     final subtotalWithTax = taxableAmount + gstAmount;

//     // Gateway fee as percentage of subtotalWithTax
//     final gatewayFee = paymentMethod != PaymentMethod.cod
//         ? subtotalWithTax * taxConfig.paymentGatewayChargePercentage / 100
//         : 0.0;

//     final total = (subtotalWithTax + gatewayFee).clamp(0.0, double.infinity);

//     return _OrderCharges(
//       totalMrp: totalMrp,
//       subtotal: totalSellingPrice,
//       mrpDiscount: mrpDiscount,
//       couponDiscount: couponSavings,
//       deliveryFee: deliveryFee,
//       deliveryFree: deliveryFree,
//       handlingFee: taxConfig.handlingCharge,
//       platformFee: taxConfig.platformCharge,
//       gstAmount: gstAmount,
//       gatewayFee: gatewayFee,
//       total: total,
//     );
//   }
// }

// // ─── payment options ───────────────────────────────────────────────────────────

// class _PaymentOption {
//   final String id;
//   final String label;
//   final String subtitle;
//   final IconData icon;
//   const _PaymentOption(
//       {required this.id,
//       required this.label,
//       required this.subtitle,
//       required this.icon});
// }

// const _kPaymentMethods = [
//   _PaymentOption(
//     id: PaymentMethod.cod,
//     label: 'Cash on Delivery',
//     subtitle: 'Pay when your order arrives',
//     icon: Icons.payments_outlined,
//   ),
//   // _PaymentOption(
//   //   id: PaymentMethod.online,
//   //   label: 'Online Payment',
//   //   subtitle: 'UPI · Cards · Net Banking',
//   //   icon: Icons.account_balance_wallet_outlined,
//   // ),
// ];

// // ─── screen ────────────────────────────────────────────────────────────────────

// class OrderSummaryScreen extends ConsumerStatefulWidget {
//   final OrderSummaryArgs orderSummaryArgs;
//   const OrderSummaryScreen({super.key, required this.orderSummaryArgs});

//   @override
//   ConsumerState<OrderSummaryScreen> createState() => _OrderSummaryScreenState();
// }

// class _OrderSummaryScreenState extends ConsumerState<OrderSummaryScreen> {
//   bool _isPlacingOrder = false;
//   bool _isSubscriptionPayment = false;
//   bool _isConfigErrorDialogVisible = false;
//   String _selectedPaymentMethod = PaymentMethod.cod;
//   // OrderModel? _pendingOnlineOrder;
//   final _upiController = TextEditingController();
//   final _couponController = TextEditingController();
//   // RazorPayHelper? _razorPay;

//   _DeliveryCalc _deliveryCalc = _DeliveryCalc.unknown;
//   bool _calculatingDelivery = true;

//   @override
//   void initState() {
//     super.initState();
//     WidgetsBinding.instance.addPostFrameCallback((_) => _initDeliveryCharge());
//     // _razorPay = RazorPayHelper(
//     //   onSuccess: (pId, oId, sig) => _handlePaymentSuccess(),
//     //   onError: (err) => _handlePaymentError(err),
//     //   onExternalWallet: (_) {},
//     // );
//   }

//   @override
//   void dispose() {
//     _upiController.dispose();
//     _couponController.dispose();
//     // _razorPay?.dispose();
//     super.dispose();
//   }

//   // Future<void> _handlePaymentSuccess() async {
//   //   if (!mounted) return;
//   //   final pendingOrder = _pendingOnlineOrder;

//   //   if (pendingOrder?.id != null) {
//   //     try {
//   //       await ref.read(orderRepositoryProvider).updateOrder(
//   //             pendingOrder!.id!,
//   //             pendingOrder.copyWith(paymentStatus: PaymentStatus.paid),
//   //           );
//   //     } catch (e) {
//   //       if (kDebugMode) debugPrint('Failed to update payment status: $e');
//   //     }
//   //   }

//   //   _pendingOnlineOrder = null;
//   //   _clearCartAndNavigate();
//   // }

//   // void _handlePaymentError(String error) {
//   //   if (!mounted) return;
//   //   setState(() => _isPlacingOrder = false);
//   //   ScaffoldMessenger.of(context)
//   //       .showSnackBar(SnackBar(content: Text("Payment failed: $error")));
//   // }

//   void _clearCartAndNavigate() {
//     ScaffoldMessenger.of(context).showSnackBar(
//         const SnackBar(content: Text("Order placed successfully!")));
//     context.go(AppRoutes.home);
//   }

//   Future<void> _sendOrderBillToWhatsApp(OrderModel order) async {
//     if (!WhatsappApiService.isConfigured) {
//       if (kDebugMode) {
//         debugPrint('WhatsApp bill sending skipped: API not configured.');
//       }
//       return;
//     }

//     final customerPhone = order.user.mobileNo.trim();
//     if (customerPhone.isEmpty) {
//       if (kDebugMode) {
//         debugPrint('WhatsApp bill sending skipped: customer phone missing.');
//       }
//       return;
//     }

//     try {
//       final pdfFile = await OrderBillGenerator.savePdf(order);
//       await WhatsappApiService.sendPdfBill(
//         customerPhone: customerPhone,
//         pdfFile: pdfFile,
//         orderNumber: order.orderNumber,
//       );
//     } catch (e) {
//       if (kDebugMode) {
//         debugPrint('Failed to send order bill on WhatsApp: $e');
//       }
//     }
//   }

//   void _onCouponTap(String code, double cartTotal, List<CouponModel> coupons) {
//     final applied = ref.read(appliedCouponProvider);
//     if (applied?.code == code) {
//       ref.read(removeCouponProvider)();
//       return;
//     }
//     final coupon = coupons.firstWhere((c) => c.code == code,
//         orElse: () => CouponModel.empty());
//     if (coupon.code.isEmpty) return;
//     final reason = coupon.rejectReason(cartTotal, 0);
//     if (reason == null) {
//       ref.read(appliedCouponProvider.notifier).apply(coupon);
//     } else {
//       ScaffoldMessenger.of(context)
//           .showSnackBar(SnackBar(content: Text(reason)));
//     }
//   }

//   Warehouse? _resolveWarehouse(
//       List<Warehouse> warehouses, String? warehouseId) {
//     if (warehouses.isEmpty) return null;
//     for (final warehouse in warehouses) {
//       if (warehouse.id == warehouseId) return warehouse;
//     }
//     return warehouses.first;
//   }

//   Future<_DeliveryCalc> _calculateDelivery(
//     Warehouse warehouse,
//     DeliveryType deliveryType,
//   ) async {
//     final address = widget.orderSummaryArgs.deliveryAddress.address;
//     final userLatLng = LatLng(address.latitude, address.longitude);
//     final config = warehouse.deliveryProfileFor(deliveryType);

//     if ((warehouse.id ?? '').isEmpty) {
//       return _DeliveryCalc(
//           charge: config.baseDeliveryCharge,
//           distanceKm: 0,
//           model: 'Base rate',
//           extraKm: 0);
//     }

//     final warehouseLatLng = LatLng(warehouse.latitude, warehouse.longitude);

//     // // Add a timeout to prevent being stuck if the distance provider hangs
//     // final distanceMeters = await ref
//     //     .read(roadDistanceBetweenCoordinatesProvider(
//     //             Tuple2(userLatLng, warehouseLatLng))
//     //         .future)
//     //     .timeout(const Duration(seconds: 10), onTimeout: () => showDialog(context: context, builder: (context) {
//     //       return AlertDialog(
//     //         title: Text("Timeout"),
//     //       );
//     //     },)
//     // );
//     //
//     //
//     //
//     //
//     //
//     // final distanceKm = (distanceMeters !) / 1000;

//     final distanceKm = await LocationUtils.distanceInKm(
//       warehouse.latitude,
//       warehouse.longitude,
//       address.latitude,
//       address.longitude,
//     );

//     if (config.fixedDeliveryChargeForKm > 0 &&
//         distanceKm! <= config.fixedDeliveryChargeForKm) {
//       return _DeliveryCalc(
//           charge: config.fixedDeliveryCharge,
//           distanceKm: distanceKm,
//           model: 'Fixed',
//           extraKm: 0);
//     } else {
//       return _DeliveryCalc(
//           charge: config.baseDeliveryCharge +
//               (distanceKm! * config.deliveryChargePerKm),
//           distanceKm: distanceKm,
//           model: 'Distance-based',
//           extraKm: 0);
//     }
//   }

//   void _showConfigErrorDialog([String? message]) {
//     if (!mounted || _isConfigErrorDialogVisible) return;

//     WidgetsBinding.instance.addPostFrameCallback((_) {
//       if (!mounted || _isConfigErrorDialogVisible) return;

//       _isConfigErrorDialogVisible = true;
//       showDialog(
//         context: context,
//         barrierDismissible: false,
//         builder: (dialogContext) => AlertDialog(
//           title: const Text("Configuration Error"),
//           content: Text(message ??
//               "Unable to fetch tax and delivery settings. Please try again later or contact support."),
//           actions: [
//             TextButton(
//               onPressed: () {
//                 Navigator.pop(dialogContext);
//                 _isConfigErrorDialogVisible = false;
//                 context.pop();
//               },
//               child: const Text("Go Back"),
//             ),
//           ],
//         ),
//       ).then((_) {
//         _isConfigErrorDialogVisible = false;
//       });
//     });
//   }

//   Future<void> _updateDeliveryCharge(Warehouse warehouse) async {
//     if (!mounted) return;
//     setState(() => _calculatingDelivery = true);
//     try {
//       final calc = await _calculateDelivery(
//         warehouse,
//         widget.orderSummaryArgs.deliveryType,
//       );
//       if (mounted) {
//         setState(() {
//           _deliveryCalc = calc;
//         });
//       }
//     } catch (e) {
//       debugPrint("Delivery calculation error: $e");
//       _showConfigErrorDialog(
//           "Failed to calculate delivery distance. Please check your internet.");
//     } finally {
//       if (mounted) {
//         setState(() => _calculatingDelivery = false);
//       }
//     }
//   }

//   Future<void> _initDeliveryCharge() async {
//     final warehouseId = widget.orderSummaryArgs.warehouseId;
//     final warehouses = ref.read(warehouseProvider).value ?? [];
//     final warehouse = _resolveWarehouse(warehouses, warehouseId);
//     if (warehouse != null) {
//       await _updateDeliveryCharge(warehouse);
//     } else {
//       setState(() => _calculatingDelivery = false);
//     }
//   }

//   bool get _upiValid {
//     if (_selectedPaymentMethod != 'UPI') return true;
//     return RegExp(r'^[\w.\-]+@[\w.\-]+$').hasMatch(_upiController.text.trim());
//   }

//   @override
//   Widget build(BuildContext context) {
//     final scheme = Theme.of(context).colorScheme;
//     final address = widget.orderSummaryArgs.deliveryAddress;
//     final products = widget.orderSummaryArgs.products;
//     final cartAsync = ref.watch(cartProvider);
//     final appliedCoupon = ref.watch(appliedCouponProvider);
//     final availableCoupons = ref
//         .watch(couponsStreamProvider)
//         .maybeWhen(data: (c) => c, orElse: () => <CouponModel>[]);

//     ref.listen<AsyncValue<List<Warehouse>>>(warehouseProvider, (prev, next) {
//       if (next.hasError) {
//         setState(() => _calculatingDelivery = false);
//         _showConfigErrorDialog("System configuration could not be loaded.");
//       }
//       next.whenData((warehouses) {
//         final warehouse =
//             _resolveWarehouse(warehouses, widget.orderSummaryArgs.warehouseId);
//         if (warehouse != null) {
//           _updateDeliveryCharge(warehouse);
//         } else if (!next.isLoading) {
//           _showConfigErrorDialog(
//               "Warehouse configuration is missing in the database.");
//         }
//       });
//     });

//     ref.listen(selectedWarehousesProvider, (prev, next) {
//       final warehouses = ref.read(warehouseProvider).value ?? [];
//       final warehouse =
//           _resolveWarehouse(warehouses, widget.orderSummaryArgs.warehouseId);
//       if (warehouse != null) _updateDeliveryCharge(warehouse);
//     });

//     final warehouseAsync = ref.watch(warehouseProvider);
//     final selectedDeliveryType = widget.orderSummaryArgs.deliveryType;
//     // Subscription checkout flow disabled.
//     const selectedIsSubscription = false;
//     final theme = Theme.of(context);

//     return Scaffold(
//       backgroundColor: theme.scaffoldBackgroundColor,
//       appBar: AppBar(
//         title: Text(
//           "Order Summary",
//           style:
//               theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
//         ),
//         centerTitle: true,
//         backgroundColor: theme.appBarTheme.backgroundColor,
//         elevation: 0,
//       ),
//       body: cartAsync.when(
//         loading: () => _loadingIndicator(scheme),
//         error: (e, st) {
//           print(e.toString());

//           return Center(child: Text("Cart Error: $e"));
//         },
//         data: (cart) => warehouseAsync.when(
//           loading: () => _loadingIndicator(scheme),
//           error: (e, st) => Center(child: Text("Warehouse Error: $e")),
//           data: (warehouses) {
//             final warehouse = _resolveWarehouse(
//               warehouses,
//               widget.orderSummaryArgs.warehouseId,
//             );
//             if (warehouse == null) {
//               return const Center(
//                 child: Text("Technical Error: Warehouse config missing."),
//               );
//             }
//             final deliveryConfig =
//                 warehouse.deliveryProfileFor(selectedDeliveryType);
//             final taxConfig = warehouse.taxConfig;
//             final filteredCartItems = cart.items.where((item) {
//               final itemDeliveryType =
//                   item.selectedDeliveryType ?? DeliveryType.quick;
//               return item.warehouseId == widget.orderSummaryArgs.warehouseId &&
//                   itemDeliveryType == selectedDeliveryType &&
//                   item.isSubscription == selectedIsSubscription;
//             }).toList();

//             double totalMrp = 0;
//             double totalSellingPrice = 0;
//             final productMap = {for (var p in products) p.id: p};
//             for (var item in filteredCartItems) {
//               final product = productMap[item.productId];
//               if (product == null) continue;
//               final variant = product.getPackVariant(item.packVariantId);
//               final price = variant?.price ?? product.price;
//               final mrp = variant?.mrp ?? product.mrp ?? price;
//               totalSellingPrice += price * item.quantity;
//               totalMrp += mrp * item.quantity;
//             }

//             final couponSavings = appliedCoupon != null
//                 ? appliedCoupon.calculateDiscount(totalSellingPrice)
//                 : 0.0;

//             final charges = _OrderCharges.compute(
//               totalMrp: totalMrp,
//               totalSellingPrice: totalSellingPrice,
//               couponSavings: couponSavings,
//               delivery: _deliveryCalc,
//               deliveryConfig: deliveryConfig,
//               taxConfig: taxConfig,
//               paymentMethod: _selectedPaymentMethod,
//             );

//             final deliveryType = selectedDeliveryType;
//             final isSubscription = selectedIsSubscription;

//             return Column(
//               children: [
//                 if (_calculatingDelivery)
//                   LinearProgressIndicator(minHeight: 2, color: scheme.primary),
//                 Expanded(
//                   child: ListView(
//                     padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
//                     children: [
//                       const SizedBox(height: 32),
//                       _AppBarContent(
//                         summary: widget.orderSummaryArgs,
//                         deliveryType: deliveryType,
//                         isSubscription: isSubscription,
//                         address: address,
//                       ),
//                       const SizedBox(height: 14),
//                       ...filteredCartItems.map((item) {
//                         final p = productMap[item.productId];
//                         if (p == null) return const SizedBox.shrink();
//                         return Padding(
//                           padding: const EdgeInsets.all(5.0),
//                           child: _ProductCard(p,
//                               quantity: item.quantity,
//                               variant: p.getPackVariant(item.packVariantId)),
//                         );
//                       }),
//                       const SizedBox(height: 14),
//                       _BillDetailsCard(
//                         charges: charges,
//                         delivery: _deliveryCalc,
//                         deliveryConfig: deliveryConfig,
//                         tax: taxConfig,
//                         appliedCoupon: appliedCoupon,
//                         paymentMethod: _selectedPaymentMethod,
//                         calculatingDelivery: _calculatingDelivery,
//                       ),
//                       const SizedBox(height: 14),
//                       _PaymentCard(
//                         selected: _selectedPaymentMethod,
//                         totalAmount: charges.total,
//                         upiController: _upiController,
//                         onChanged: (m) =>
//                             setState(() => _selectedPaymentMethod = m),
//                       ),
//                       const SizedBox(height: 14),
//                     ],
//                   ),
//                 ),
//                 _BottomBar(
//                   charges: charges,
//                   paymentMethod: _selectedPaymentMethod,
//                   canPlace: !_calculatingDelivery && _upiValid,
//                   isPlacingOrder: _isPlacingOrder,
//                   couponWidget: _CouponCard(
//                     couponController: _couponController,
//                     availableCoupons: availableCoupons,
//                     appliedCoupon: appliedCoupon,
//                     cartTotal: totalSellingPrice,
//                     onCouponTap: (code) =>
//                         _onCouponTap(code, totalSellingPrice, availableCoupons),
//                   ),
//                   onPlaceOrder: () => _placeOrder(products, address, charges),
//                 ),
//               ],
//             );
//           },
//         ),
//       ),
//     );
//   }

//   Widget _loadingIndicator(ColorScheme scheme) {
//     return Center(
//       child: LoadingAnimationWidget.staggeredDotsWave(
//           color: scheme.primary, size: 40),
//     );
//   }

//   Future<void> _placeOrder(
//     List<ProductModel> items,
//     FullDeliveryAddress address,
//     _OrderCharges charges,
//   ) async {
//     if (_selectedPaymentMethod == 'UPI' && !_upiValid) {
//       ScaffoldMessenger.of(context).showSnackBar(
//           const SnackBar(content: Text('Please enter a valid UPI ID')));
//       return;
//     }

//     final warehouseId = widget.orderSummaryArgs.warehouseId;
//     final warehouses = ref.read(warehouseProvider).value ?? [];
//     final warehouse = _resolveWarehouse(warehouses, warehouseId);

//     if (warehouse == null) {
//       _showConfigErrorDialog();
//       return;
//     }

//     final selectedDeliveryType = widget.orderSummaryArgs.deliveryType;
//     final selectedDeliveryConfig =
//         warehouse.deliveryProfileFor(selectedDeliveryType);
//     final selectedDeliveryBoyConfig =
//         warehouse.deliveryBoyProfileFor(selectedDeliveryType);
//     final freshCalc = await _calculateDelivery(warehouse, selectedDeliveryType);
//     final freshCharges = _OrderCharges.compute(
//       totalMrp: charges.subtotal + charges.mrpDiscount,
//       totalSellingPrice: charges.subtotal,
//       couponSavings: charges.couponDiscount,
//       delivery: freshCalc,
//       deliveryConfig: selectedDeliveryConfig,
//       taxConfig: warehouse.taxConfig,
//       paymentMethod: _selectedPaymentMethod,
//     );

//     setState(() => _isPlacingOrder = true);

//     try {
//       final orderRepo = ref.read(orderRepositoryProvider);
//       final orderNumber = await orderRepo.generateOrderNumber();
//       final productMap = {for (var p in items) p.id: p};
//       final currentCart = ref.read(cartProvider).value;
//       if (currentCart == null) return;
//       // Subscription order placement disabled.
//       const selectedIsSubscription = false;
//       final filteredCartItems = currentCart.items.where((item) {
//         final itemDeliveryType =
//             item.selectedDeliveryType ?? DeliveryType.quick;
//         return item.warehouseId == widget.orderSummaryArgs.warehouseId &&
//             itemDeliveryType == selectedDeliveryType &&
//             item.isSubscription == selectedIsSubscription;
//       }).toList();

//       final appliedCoupon = ref.read(appliedCouponProvider);
//       final deliveryConfigSnapshot = DeliveryChargeProfile(
//         deliveryTypeApplied: freshCalc.model,
//         baseDeliveryCharge: selectedDeliveryConfig.baseDeliveryCharge,
//         deliveryChargePerKm: selectedDeliveryConfig.deliveryChargePerKm,
//         fixedDeliveryCharge: selectedDeliveryConfig.fixedDeliveryCharge,
//         fixedDeliveryChargeForKm:
//             selectedDeliveryConfig.fixedDeliveryChargeForKm,
//         freeDeliveryThreshold: selectedDeliveryConfig.freeDeliveryThreshold,
//         freeDeliveryDays: selectedDeliveryConfig.freeDeliveryDays,
//       );
//       final deliveryBoyConfigSnapshot = DeliveryBoyChargeProfile(
//         baseDeliveryCharge: selectedDeliveryBoyConfig.baseDeliveryCharge,
//         deliveryChargePerKm: selectedDeliveryBoyConfig.deliveryChargePerKm,
//         fixedDeliveryCharge: selectedDeliveryBoyConfig.fixedDeliveryCharge,
//         fixedDeliveryChargeForKm:
//             selectedDeliveryBoyConfig.fixedDeliveryChargeForKm,
//         deliveryCharge: freshCalc.charge,
//         estimatedDeliveryBoyPayout: freshCalc.charge,
//       );
//       final deliveryType = selectedDeliveryType;

//       final Map<String, OrderProductDetail> productDetails = {};
//       for (var cartItem in filteredCartItems) {
//         final product = productMap[cartItem.productId];
//         if (product == null || product.id == null) continue;
//         final variant = product.getPackVariant(cartItem.packVariantId);
//         final price = variant?.price ?? product.price;
//         final mrp = variant?.mrp ?? product.mrp;
//         productDetails['${product.id}_${cartItem.packVariantId}'] =
//             OrderProductDetail(
//           finalAmount: price * cartItem.quantity,
//           packVariantId: cartItem.packVariantId,
//           packSize: variant?.packSize ?? 1,
//           pricePerPack: price,
//           mrpPerPack: mrp,
//           quantity: cartItem.quantity,
//         );
//       }

//       final paymentMethodValue = _selectedPaymentMethod;

//       final snapshotWarehouseId = warehouse.id ?? warehouseId ?? '';

//       // ── REGULAR ORDER PATH ───────────────────────────────────────────────
//       final order = OrderModel(
//         warehouseId: snapshotWarehouseId,
//         userId: address.user.userId,
//         deliveryType: deliveryType,
//         repeatSchedule: widget.orderSummaryArgs.repeatSchedule,
//         orderNumber: orderNumber,
//         subtotal: freshCharges.subtotal,
//         discount: freshCharges.mrpDiscount + freshCharges.couponDiscount,
//         deliveryCharge: freshCharges.deliveryFee,
//         total: freshCharges.total,
//         status: OrderStatus.pending,
//         paymentMethod: paymentMethodValue,
//         paymentStatus: _selectedPaymentMethod == PaymentMethod.cod
//             ? PaymentStatus.pending
//             : PaymentStatus.awaitingPayment,
//         user: address.user,
//         deliveryAddress: address.address,
//         products: items,
//         productDetails: productDetails,
//         appliedCouponCode: appliedCoupon?.code,
//         deliveryConfig: deliveryConfigSnapshot,
//         deliveryBoyConfig: deliveryBoyConfigSnapshot,
//         taxConfig: warehouse.taxConfig,
//       );

//       final orderId = await orderRepo.createOrder(order);
//       final persistedOrder = order.copyWith(id: orderId);
//       await _sendOrderBillToWhatsApp(persistedOrder);

//       final cartNotifier = ref.read(cartProvider.notifier);
//       for (var item in filteredCartItems) {
//         try {
//           await cartNotifier.removeFromCart(item);
//         } catch (_) {}
//       }

//       _clearCartAndNavigate();
//     } catch (e) {
//       if (mounted) {
//         print(e.toString());
//         if (kDebugMode) debugPrint(e.toString());
//         ScaffoldMessenger.of(context)
//             .showSnackBar(SnackBar(content: Text("Failed to place order: $e")));
//       }
//     } finally {
//       if (mounted) setState(() => _isPlacingOrder = false);
//     }
//   }
// }

// // ─────────────────────────────────────────────────────────────────────────────
// // BILL DETAILS CARD
// // ─────────────────────────────────────────────────────────────────────────────

// class _BillDetailsCard extends StatelessWidget {
//   final _OrderCharges charges;
//   final _DeliveryCalc delivery;
//   final DeliveryChargeProfile deliveryConfig;
//   final WarehouseTaxConfig tax;
//   final CouponModel? appliedCoupon;

//   final String paymentMethod;
//   final bool calculatingDelivery;

//   const _BillDetailsCard({
//     required this.charges,
//     required this.delivery,
//     required this.deliveryConfig,
//     required this.tax,
//     required this.appliedCoupon,
//     required this.paymentMethod,
//     required this.calculatingDelivery,
//   });

//   static String _f(double v) => "₹${v.toStringAsFixed(2)}";

//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     final scheme = theme.colorScheme;
//     final totalSavings = charges.mrpDiscount + charges.couponDiscount;

//     return Container(
//       decoration: BoxDecoration(
//         color: scheme.surface,
//         borderRadius: BorderRadius.circular(20.r),
//         border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.3)),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withValues(alpha: 0.03),
//             blurRadius: 15,
//             offset: const Offset(0, 5),
//           )
//         ],
//       ),
//       child: Padding(
//         padding: EdgeInsets.all(20.w),
//         child: Column(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             Row(children: [
//               Container(
//                 padding: EdgeInsets.all(8.w),
//                 decoration: BoxDecoration(
//                   color: scheme.primary.withValues(alpha: 0.1),
//                   shape: BoxShape.circle,
//                 ),
//                 child: Icon(Icons.receipt_long_rounded,
//                     size: 18.sp, color: scheme.primary),
//               ),
//               SizedBox(width: 12.w),
//               Text(
//                 "Bill Details",
//                 style: theme.textTheme.titleMedium
//                     ?.copyWith(fontWeight: FontWeight.w800),
//               ),
//             ]),
//             SizedBox(height: 20.h),
//             _sectionLabel(context, "ITEMS"),
//             SizedBox(height: 10.h),
//             _row(context, "Items Total (MRP)", _f(charges.totalMrp)),
//             if (charges.mrpDiscount > 0)
//               _row(context, "Product Discount", "−${_f(charges.mrpDiscount)}",
//                   color: AppColors.success),
//             if (charges.couponDiscount > 0)
//               _row(
//                 context,
//                 "Coupon (${appliedCoupon?.code ?? 'Savings'})",
//                 "−${_f(charges.couponDiscount)}",
//                 color: AppColors.success,
//               ),
//             SizedBox(height: 8.h),
//             _row(context, "Items Subtotal", _f(charges.subtotal), isBold: true),
//             SizedBox(height: 16.h),
//             const Divider(height: 1, thickness: 0.5),
//             SizedBox(height: 16.h),
//             _sectionLabel(context, "DELIVERY"),
//             SizedBox(height: 10.h),
//             _deliverySection(context, scheme, theme),
//             SizedBox(height: 16.h),
//             const Divider(height: 1, thickness: 0.5),
//             SizedBox(height: 16.h),
//             _sectionLabel(context, "TAXES & CHARGES"),
//             SizedBox(height: 10.h),
//             if (tax.platformCharge > 0)
//               _row(context, "Platform Fee", _f(charges.platformFee)),
//             if (tax.handlingCharge > 0)
//               _row(context, "Handling Charge", _f(charges.handlingFee)),
//             if (tax.gstPercentage > 0)
//               _row(
//                 context,
//                 "GST (${tax.gstPercentage.toStringAsFixed(1)}%)",
//                 _f(charges.gstAmount),
//               ),
//             if (charges.gatewayFee > 0)
//               _row(
//                 context,
//                 "Payment Gateway Fee",
//                 _f(charges.gatewayFee),
//               ),
//             SizedBox(height: 20.h),
//             Container(
//               padding: EdgeInsets.all(16.w),
//               decoration: BoxDecoration(
//                 color: scheme.primary.withValues(alpha: 0.05),
//                 borderRadius: BorderRadius.circular(12.r),
//               ),
//               child: Row(
//                 mainAxisAlignment: MainAxisAlignment.spaceBetween,
//                 children: [
//                   Text(
//                     "Total Payable",
//                     style: theme.textTheme.titleSmall
//                         ?.copyWith(fontWeight: FontWeight.w800),
//                   ),
//                   Text(
//                     _f(charges.total),
//                     style: theme.textTheme.titleMedium?.copyWith(
//                       fontWeight: FontWeight.w900,
//                       color: scheme.primary,
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//             if (totalSavings > 0) ...[
//               SizedBox(height: 12.h),
//               Container(
//                 width: double.infinity,
//                 padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
//                 decoration: BoxDecoration(
//                   color: AppColors.success.withValues(alpha: 0.08),
//                   borderRadius: BorderRadius.circular(10.r),
//                 ),
//                 child: Row(
//                   mainAxisAlignment: MainAxisAlignment.center,
//                   children: [
//                     const Icon(Icons.savings_rounded,
//                         size: 16, color: AppColors.success),
//                     SizedBox(width: 8.w),
//                     Text(
//                       "You're saving ${_f(totalSavings)} on this order!",
//                       style: theme.textTheme.labelMedium?.copyWith(
//                         color: AppColors.successDark,
//                         fontWeight: FontWeight.w800,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             ],
//           ],
//         ),
//       ),
//     );
//   }

//   Widget _deliverySection(
//       BuildContext context, ColorScheme scheme, ThemeData theme) {
//     if (calculatingDelivery) {
//       return Center(
//         child: Padding(
//           padding: const EdgeInsets.symmetric(vertical: 6),
//           child: Row(children: [
//             SizedBox(
//               height: 14,
//               child: AppLoader(strokeWidth: 1.5, color: scheme.primary),
//             ),
//             const SizedBox(width: 30),
//             // Text("Calculating delivery charge…",
//             //     style: theme.textTheme.bodySmall
//             //         ?.copyWith(color: scheme.onSurfaceVariant)),
//           ]),
//         ),
//       );
//     }

//     final isDistanceBased = delivery.model == 'Distance-based';
//     final isFree = charges.deliveryFree;

//     return Column(
//       crossAxisAlignment: CrossAxisAlignment.start,
//       children: [
//         // distance + model chips
//         if (delivery.distanceKm > 0) ...[
//           Wrap(spacing: 8, runSpacing: 6, children: [
//             _chip(context,
//                 icon: Icons.route_outlined,
//                 label: "${delivery.distanceKm.toStringAsFixed(2)} km away"),
//             _chip(context,
//                 icon: Icons.local_shipping_outlined, label: delivery.model),
//           ]),
//           const SizedBox(height: 10),
//         ],

//         // pricing rows
//         if (delivery.model == 'Fixed')
//           _row(
//             context,
//             "Fixed Rate (<= ${deliveryConfig.fixedDeliveryChargeForKm.toStringAsFixed(1)} km)",
//             _f(deliveryConfig.fixedDeliveryCharge),
//           ),
//         if (isDistanceBased) ...[
//           if (deliveryConfig.baseDeliveryCharge > 0)
//             _row(context, "Base Delivery Charge",
//                 _f(deliveryConfig.baseDeliveryCharge)),
//           if (delivery.distanceKm > 0 && deliveryConfig.deliveryChargePerKm > 0)
//             _row(
//               context,
//               "Distance Charge (${delivery.distanceKm.toStringAsFixed(2)} km x ${_f(deliveryConfig.deliveryChargePerKm)}/km)",
//               _f(delivery.distanceKm * deliveryConfig.deliveryChargePerKm),
//             ),
//         ],
//         if (delivery.model == 'Base rate')
//           _row(context, "Base Delivery Charge",
//               _f(deliveryConfig.baseDeliveryCharge)),

//         // free delivery banner
//         if (isFree && deliveryConfig.freeDeliveryThreshold > 0) ...[
//           const SizedBox(height: 6),
//           Container(
//             padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
//             decoration: BoxDecoration(
//               color: AppColors.success.withValues(alpha: 0.08),
//               borderRadius: BorderRadius.circular(6),
//               border:
//                   Border.all(color: AppColors.success.withValues(alpha: 0.3)),
//             ),
//             child: Text(
//               "Free delivery - order >= ${_f(deliveryConfig.freeDeliveryThreshold)}",
//               style: Theme.of(context).textTheme.labelSmall?.copyWith(
//                   color: AppColors.successDark, fontWeight: FontWeight.w600),
//             ),
//           ),
//         ],

//         const SizedBox(height: 6),
//         _row(
//           context,
//           "Delivery Fee",
//           isFree ? "FREE" : _f(charges.deliveryFee),
//           color: isFree ? AppColors.success : null,
//           isBold: true,
//         ),
//       ],
//     );
//   }

//   Widget _sectionLabel(BuildContext context, String title) {
//     final scheme = Theme.of(context).colorScheme;
//     return Text(title,
//         style: Theme.of(context).textTheme.labelSmall?.copyWith(
//             fontWeight: FontWeight.bold,
//             color: scheme.onSurfaceVariant,
//             letterSpacing: 0.8));
//   }

//   Widget _row(BuildContext context, String label, String value,
//       {Color? color, bool isBold = false, String? hint}) {
//     final theme = Theme.of(context);
//     final scheme = theme.colorScheme;
//     return Padding(
//       padding: const EdgeInsets.symmetric(vertical: 3),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               Expanded(
//                 child: Text(label,
//                     style: theme.textTheme.bodySmall?.copyWith(
//                       fontWeight: isBold ? FontWeight.w600 : FontWeight.normal,
//                       color: isBold ? null : scheme.onSurfaceVariant,
//                     )),
//               ),
//               const SizedBox(width: 16),
//               Text(value,
//                   style: theme.textTheme.bodySmall?.copyWith(
//                       fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
//                       color: color)),
//             ],
//           ),
//           if (hint != null)
//             Padding(
//               padding: const EdgeInsets.only(top: 1),
//               child: Text(hint,
//                   style: theme.textTheme.labelSmall
//                       ?.copyWith(color: scheme.onSurfaceVariant)),
//             ),
//         ],
//       ),
//     );
//   }

//   Widget _chip(BuildContext context,
//       {required IconData icon, required String label}) {
//     final scheme = Theme.of(context).colorScheme;
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
//       decoration: BoxDecoration(
//         color: scheme.surfaceContainerHighest,
//         borderRadius: BorderRadius.circular(20),
//       ),
//       child: Row(mainAxisSize: MainAxisSize.min, children: [
//         Icon(icon, size: 13, color: scheme.onSurfaceVariant),
//         const SizedBox(width: 4),
//         Text(label,
//             style: Theme.of(context).textTheme.labelSmall?.copyWith(
//                 color: scheme.onSurfaceVariant, fontWeight: FontWeight.w500)),
//       ]),
//     );
//   }
// }

// // ─────────────────────────────────────────────────────────────────────────────
// // PAYMENT CARD
// // ─────────────────────────────────────────────────────────────────────────────

// class _PaymentCard extends ConsumerWidget {
//   final String selected;
//   final TextEditingController upiController;
//   final double totalAmount;

//   late String selectedOnlinePaymentMethod;
//   final _formKey = GlobalKey<FormState>();
//   // from key value

//   final ValueChanged<String> onChanged;

//   _PaymentCard(
//       {required this.selected,
//       required this.upiController,
//       required this.totalAmount,
//       required this.onChanged});

//   @override
//   Widget build(BuildContext context, WidgetRef ref) {
//     final theme = Theme.of(context);
//     final scheme = theme.colorScheme;

//     return Card(
//       surfaceTintColor: scheme.surface,
//       shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
//       child: Padding(
//         padding: const EdgeInsets.all(16),
//         child: Column(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             Row(children: [
//               Icon(Icons.lock_outlined, size: 18, color: scheme.primary),
//               const SizedBox(width: 8),
//               Text('Payment Method',
//                   style: theme.textTheme.titleMedium
//                       ?.copyWith(fontWeight: FontWeight.w600)),
//             ]),
//             const SizedBox(height: 4),
//             Text('All transactions are encrypted & secure',
//                 style: theme.textTheme.bodySmall
//                     ?.copyWith(color: scheme.onSurfaceVariant)),
//             const SizedBox(height: 14),
//             ..._kPaymentMethods.map((m) => _PaymentTile(
//                 method: m,
//                 isSelected: selected == m.id,
//                 onTap: () {
//                   onChanged(m.id);
//                 })),
//           ],
//         ),
//       ),
//     );
//   }
// }

// class __BuildQrView extends ConsumerWidget {
//   @override
//   Widget build(BuildContext context, WidgetRef ref) {
//     return ImageBuilder(
//       image: const AssetImage("assets/images/upi_logo.png"),
//       fit: BoxFit.cover,
//       height: 200,
//       width: 200,
//       borderRadius: 20,
//     );
//   }
// }

// class _PaymentTile extends StatelessWidget {
//   final _PaymentOption method;
//   final bool isSelected;
//   final VoidCallback onTap;

//   const _PaymentTile(
//       {required this.method, required this.isSelected, required this.onTap});

//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     final scheme = theme.colorScheme;

//     return AnimatedContainer(
//       duration: const Duration(milliseconds: 180),
//       margin: const EdgeInsets.only(bottom: 10),
//       decoration: BoxDecoration(
//         color: isSelected
//             ? scheme.primary.withValues(alpha: 0.06)
//             : scheme.surfaceContainerLowest,
//         borderRadius: BorderRadius.circular(10),
//         border: Border.all(
//             color: isSelected ? scheme.primary : scheme.outlineVariant,
//             width: isSelected ? 1.8 : 1),
//       ),
//       child: InkWell(
//         onTap: onTap,
//         borderRadius: BorderRadius.circular(10),
//         child: Padding(
//           padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
//           child: Row(children: [
//             Container(
//               width: 40,
//               height: 40,
//               decoration: BoxDecoration(
//                 color: isSelected
//                     ? scheme.primary.withValues(alpha: 0.12)
//                     : scheme.surfaceContainerHighest,
//                 borderRadius: BorderRadius.circular(8),
//               ),
//               child: Icon(method.icon,
//                   size: 22,
//                   color: isSelected ? scheme.primary : scheme.onSurfaceVariant),
//             ),
//             const SizedBox(width: 14),
//             Expanded(
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   Text(method.label,
//                       style: theme.textTheme.bodyMedium?.copyWith(
//                           fontWeight: FontWeight.w600,
//                           color: isSelected ? scheme.primary : null)),
//                   const SizedBox(height: 2),
//                   Text(method.subtitle,
//                       style: theme.textTheme.bodySmall
//                           ?.copyWith(color: scheme.onSurfaceVariant)),
//                 ],
//               ),
//             ),
//             AnimatedSwitcher(
//               duration: const Duration(milliseconds: 200),
//               child: isSelected
//                   ? Icon(Icons.check_circle,
//                       key: const ValueKey('c'), color: scheme.primary, size: 22)
//                   : Icon(Icons.radio_button_unchecked,
//                       key: const ValueKey('u'),
//                       color: scheme.outlineVariant,
//                       size: 22),
//             ),
//           ]),
//         ),
//       ),
//     );
//   }
// }

// class _UpiInput extends StatelessWidget {
//   final TextEditingController controller;
//   const _UpiInput({required this.controller});

//   @override
//   Widget build(BuildContext context) {
//     final scheme = Theme.of(context).colorScheme;
//     return TextFormField(
//       controller: controller,
//       keyboardType: TextInputType.emailAddress,
//       textInputAction: TextInputAction.done,
//       decoration: InputDecoration(
//         labelText: 'UPI ID',
//         hintText: 'yourname@upi',
//         prefixIcon: const Icon(Icons.alternate_email, size: 20),
//         border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
//         focusedBorder: OutlineInputBorder(
//           borderRadius: BorderRadius.circular(10),
//           borderSide: BorderSide(color: scheme.primary, width: 1.8),
//         ),
//         helperText: 'e.g. name@okicici · name@ybl · name@paytm',
//       ),
//       autovalidateMode: AutovalidateMode.onUserInteraction,
//       validator: (v) {
//         final val = v?.trim() ?? '';
//         if (val.isEmpty) return 'UPI ID is required';
//         if (!RegExp(r'^[\w.\-]+@[\w.\-]+$').hasMatch(val)) {
//           return 'Enter a valid UPI ID (e.g. name@upi)';
//         }
//         return null;
//       },
//     );
//   }
// }

// // ─────────────────────────────────────────────────────────────────────────────
// // BOTTOM BAR
// // ─────────────────────────────────────────────────────────────────────────────

// class _BottomBar extends StatelessWidget {
//   final _OrderCharges charges;
//   final String paymentMethod;
//   final bool canPlace;
//   final VoidCallback onPlaceOrder;
//   final bool isPlacingOrder;
//   final Widget couponWidget;

//   const _BottomBar({
//     required this.charges,
//     required this.paymentMethod,
//     required this.canPlace,
//     required this.onPlaceOrder,
//     required this.isPlacingOrder,
//     required this.couponWidget,
//   });

//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     final scheme = theme.colorScheme;

//     return Container(
//       decoration: BoxDecoration(
//         color: scheme.surface,
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withValues(alpha: 0.08),
//             blurRadius: 15,
//             offset: const Offset(0, -5),
//           )
//         ],
//         borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
//       ),
//       child: Column(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           Padding(
//             padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
//             child: couponWidget,
//           ),
//           Container(
//             padding: EdgeInsets.fromLTRB(
//                 20.w, 8.h, 20.w, MediaQuery.of(context).padding.bottom + 12.h),
//             child: Row(
//               children: [
//                 Expanded(
//                   child: Column(
//                     mainAxisSize: MainAxisSize.min,
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       Text(
//                         'TOTAL PAYABLE',
//                         style: theme.textTheme.labelSmall?.copyWith(
//                           fontWeight: FontWeight.w800,
//                           color: theme.colorScheme.onSurfaceVariant,
//                           letterSpacing: 0.5,
//                         ),
//                       ),
//                       Text(
//                         "₹${charges.total.toStringAsFixed(2)}",
//                         style: theme.textTheme.headlineSmall?.copyWith(
//                           fontWeight: FontWeight.w900,
//                           color: theme.colorScheme.primary,
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//                 SizedBox(width: 16.w),
//                 SizedBox(
//                   height: 54.h,
//                   width: 160.w,
//                   child: ElevatedButton(
//                     onPressed:
//                         (isPlacingOrder || !canPlace) ? null : onPlaceOrder,
//                     style: ElevatedButton.styleFrom(
//                       backgroundColor: theme.colorScheme.primary,
//                       foregroundColor: theme.colorScheme.onPrimary,
//                       elevation: 0,
//                       shape: RoundedRectangleBorder(
//                         borderRadius: BorderRadius.circular(16.r),
//                       ),
//                     ),
//                     child: isPlacingOrder
//                         ? const SizedBox(
//                             width: 20,
//                             height: 20,
//                             child:
//                                 AppLoader(strokeWidth: 2, color: Colors.white))
//                         : Text(
//                             paymentMethod == PaymentMethod.cod
//                                 ? 'PLACE ORDER'
//                                 : 'PAY NOW',
//                             style: TextStyle(
//                               fontSize: 15.sp,
//                               fontWeight: FontWeight.w900,
//                               letterSpacing: 0.5,
//                             ),
//                           ),
//                   ),
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }

// class _AppBarContent extends StatelessWidget {
//   final OrderSummaryArgs summary;
//   final DeliveryType deliveryType;
//   final bool isSubscription;
//   final FullDeliveryAddress address;

//   const _AppBarContent({
//     required this.summary,
//     required this.deliveryType,
//     required this.isSubscription,
//     required this.address,
//   });

//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     final (label, eta, icon) = switch (deliveryType) {
//       DeliveryType.quick => (
//           'Quick Delivery',
//           '', // 'Arrives in ~10 minutes',
//           Icons.flash_on
//         ),
//       DeliveryType.scheduled => (
//           'Scheduled Delivery',
//           'Choose delivery time',
//           Icons.schedule
//         ),
//     };

//     return Column(
//       children: [
//         Container(
//           padding: const EdgeInsets.all(14),
//           decoration: BoxDecoration(
//             color: theme.colorScheme.surface,
//             borderRadius: BorderRadius.circular(14),
//             border:
//                 Border.all(color: theme.dividerColor.withValues(alpha: 0.08)),
//           ),
//           child: Row(children: [
//             Container(
//               padding: const EdgeInsets.all(10),
//               decoration: BoxDecoration(
//                 color: deliveryType.color.withValues(alpha: 0.1),
//                 borderRadius: BorderRadius.circular(10),
//               ),
//               child: Icon(icon, color: deliveryType.color),
//             ),
//             const SizedBox(width: 12),
//             Expanded(
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   Text(label,
//                       style: theme.textTheme.titleMedium
//                           ?.copyWith(fontWeight: FontWeight.w600)),
//                   const SizedBox(height: 3),
//                   Text(eta,
//                       style: theme.textTheme.bodySmall?.copyWith(
//                           color: Colors.white, fontWeight: FontWeight.w500)),
//                   const SizedBox(height: 2),
//                   Text("Review your order before placing it",
//                       style: theme.textTheme.bodySmall?.copyWith(
//                           color: theme.colorScheme.onSurfaceVariant)),

// // if Scheduled deliver  then show this widget to show recurring  schdule
//                 ],
//               ),
//             ),
//             Container(
//               padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
//               decoration: BoxDecoration(
//                 color: deliveryType.color.withValues(alpha: 0.12),
//                 borderRadius: BorderRadius.circular(20),
//               ),
//               child: Text(label,
//                   style: theme.textTheme.labelSmall?.copyWith(
//                       fontWeight: FontWeight.w600, color: deliveryType.color)),
//             ),
//           ]),
//         ),
//         SizedBox(
//           height: 10.h,
//         ),
//         if (summary.repeatSchedule != null)
//           RepeatScheduleCard(schedule: summary.repeatSchedule!),
//         _DeliveryAddressCard(address),
//       ],
//     );
//   }
// }

// class _DeliveryAddressCard extends StatelessWidget {
//   final FullDeliveryAddress address;
//   const _DeliveryAddressCard(this.address);

//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     final scheme = theme.colorScheme;

//     return Container(
//       decoration: BoxDecoration(
//         color: scheme.surface,
//         borderRadius: BorderRadius.circular(12),
//         border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
//       ),
//       child: Padding(
//         padding: const EdgeInsets.all(14),
//         child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
//           Container(
//             padding: const EdgeInsets.all(8),
//             decoration: BoxDecoration(
//               color: scheme.primary.withValues(alpha: 0.1),
//               borderRadius: BorderRadius.circular(8),
//             ),
//             child: Icon(Icons.location_on_outlined,
//                 color: scheme.primary, size: 20),
//           ),
//           const SizedBox(width: 12),
//           Expanded(
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Text("Deliver to",
//                     style: theme.textTheme.labelSmall
//                         ?.copyWith(color: scheme.onSurfaceVariant)),
//                 const SizedBox(height: 4),
//                 Text(address.user.userName,
//                     style: theme.textTheme.titleSmall
//                         ?.copyWith(fontWeight: FontWeight.w600)),
//                 const SizedBox(height: 2),
//                 Text(address.address.fullAddress(),
//                     style: theme.textTheme.bodySmall),
//                 const SizedBox(height: 4),
//                 Row(children: [
//                   Icon(Icons.phone_outlined,
//                       size: 13, color: scheme.onSurfaceVariant),
//                   const SizedBox(width: 4),
//                   Text(address.user.mobileNo, style: theme.textTheme.bodySmall),
//                 ]),
//               ],
//             ),
//           ),
//         ]),
//       ),
//     );
//   }
// }

// class _ProductCard extends StatelessWidget {
//   final ProductModel product;
//   final int quantity;
//   final PackVariant? variant;

//   const _ProductCard(this.product, {required this.quantity, this.variant});

//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     final scheme = theme.colorScheme;
//     final price = variant?.price ?? product.price;
//     final mrp = variant?.mrp ?? product.mrp;
//     final packLabel =
//         variant != null ? 'Pack of ${variant!.packSize}' : product.unit;
//     final lineTotal = price * quantity;

//     return Container(
//       decoration: BoxDecoration(
//         color: scheme.surface,
//         borderRadius: BorderRadius.circular(12),
//         border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
//         boxShadow: [
//           BoxShadow(
//             color: scheme.shadow.withValues(alpha: 0.05),
//             blurRadius: 8,
//             offset: const Offset(0, 2),
//           )
//         ],
//       ),
//       child: Padding(
//         padding: const EdgeInsets.all(10),
//         child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
//           ClipRRect(
//             borderRadius: BorderRadius.circular(8),
//             child: Container(
//               height: 70,
//               width: 70,
//               decoration: BoxDecoration(
//                 borderRadius: BorderRadius.circular(8),
//                 color: scheme.surfaceContainerHighest,
//               ),
//               child: product.imageUrls.isNotEmpty
//                   ? ImageBuilder(
//                       url: product.imageUrls.first,
//                       width: 70,
//                       height: 70,
//                       fit: BoxFit.cover,
//                     )
//                   : Icon(Icons.image_not_supported,
//                       color: scheme.onSurfaceVariant),
//             ),
//           ),
//           const SizedBox(width: 12),
//           Expanded(
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Text(product.name,
//                     maxLines: 2,
//                     overflow: TextOverflow.ellipsis,
//                     style: theme.textTheme.bodyLarge
//                         ?.copyWith(fontWeight: FontWeight.w600)),
//                 const SizedBox(height: 4),
//                 Text(packLabel, style: theme.textTheme.bodySmall),
//                 const SizedBox(height: 2),
//                 Text("Qty: $quantity  ·  ₹${price.toStringAsFixed(2)} each",
//                     style: theme.textTheme.bodySmall),
//                 const SizedBox(height: 8),
//                 Container(
//                   padding: const EdgeInsets.all(8),
//                   decoration: BoxDecoration(
//                     color: scheme.surfaceContainerLow,
//                     borderRadius: BorderRadius.circular(8),
//                   ),
//                   child: Column(children: [
//                     Row(
//                       mainAxisAlignment: MainAxisAlignment.spaceBetween,
//                       children: [
//                         Text("Item Total",
//                             style: theme.textTheme.labelSmall
//                                 ?.copyWith(fontWeight: FontWeight.bold)),
//                         Text("₹${lineTotal.toStringAsFixed(2)}",
//                             style: theme.textTheme.labelSmall
//                                 ?.copyWith(fontWeight: FontWeight.bold)),
//                       ],
//                     ),
//                     if (mrp != null && (mrp * quantity) > lineTotal)
//                       Padding(
//                         padding: const EdgeInsets.only(top: 2),
//                         child: Row(
//                           mainAxisAlignment: MainAxisAlignment.spaceBetween,
//                           children: [
//                             Text("MRP",
//                                 style: theme.textTheme.labelSmall
//                                     ?.copyWith(color: scheme.onSurfaceVariant)),
//                             Text("₹${(mrp * quantity).toStringAsFixed(2)}",
//                                 style: theme.textTheme.labelSmall?.copyWith(
//                                     decoration: TextDecoration.lineThrough,
//                                     color: scheme.onSurfaceVariant)),
//                           ],
//                         ),
//                       ),
//                   ]),
//                 ),
//               ],
//             ),
//           ),
//         ]),
//       ),
//     );
//   }
// }

// class _CouponCard extends StatelessWidget {
//   final List<CouponModel> availableCoupons;
//   final CouponModel? appliedCoupon;
//   final double cartTotal;
//   final TextEditingController couponController;
//   final void Function(String) onCouponTap;

//   const _CouponCard({
//     required this.couponController,
//     required this.availableCoupons,
//     required this.appliedCoupon,
//     required this.cartTotal,
//     required this.onCouponTap,
//   });

//   Future<void> _showBottomSheet(BuildContext context) async {
//     final theme = Theme.of(context);
//     await showModalBottomSheet<void>(
//       context: context,
//       isScrollControlled: true,
//       builder: (ctx) => Padding(
//         padding: EdgeInsets.only(
//           bottom: MediaQuery.of(ctx).viewInsets.bottom,
//           left: 16,
//           right: 16,
//           top: 24,
//         ),
//         child: Column(
//           mainAxisSize: MainAxisSize.min,
//           crossAxisAlignment: CrossAxisAlignment.stretch,
//           children: [
//             Text("Enter Coupon Code",
//                 style: theme.textTheme.titleMedium
//                     ?.copyWith(fontWeight: FontWeight.bold)),
//             const SizedBox(height: 16),
//             TextField(
//               controller: couponController,
//               autofocus: true,
//               textCapitalization: TextCapitalization.characters,
//               decoration: InputDecoration(
//                 hintText: 'e.g. ECO50',
//                 border:
//                     OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
//                 suffixIcon: IconButton(
//                   icon: const Icon(Icons.clear),
//                   onPressed: () => couponController.clear(),
//                 ),
//               ),
//             ),
//             const SizedBox(height: 16),
//             Row(
//               mainAxisAlignment: MainAxisAlignment.end,
//               children: <Widget>[
//                 TextButton(
//                     onPressed: () => Navigator.of(ctx).pop(),
//                     child: const Text('Cancel')),
//                 const SizedBox(width: 8),
//                 FilledButton(
//                   onPressed: () {
//                     final code = couponController.text.trim().toUpperCase();
//                     Navigator.of(ctx).pop();
//                     if (code.isNotEmpty) onCouponTap(code);
//                   },
//                   child: const Text('Apply'),
//                 ),
//               ],
//             ),
//             const SizedBox(height: 24),
//           ],
//         ),
//       ),
//     );
//   }

//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     final scheme = theme.colorScheme;
//     final isApplied = appliedCoupon != null;

//     return Card(
//       surfaceTintColor: scheme.surface,
//       shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
//       child: InkWell(
//         onTap: isApplied
//             ? null
//             : () => _showBottomSheet(
//                   context,
//                 ),
//         borderRadius: BorderRadius.circular(12),
//         child: Padding(
//           padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
//           child: Row(children: [
//             Icon(Icons.local_offer_outlined,
//                 color: isApplied ? AppColors.success : scheme.primary,
//                 size: 22),
//             const SizedBox(width: 12),
//             Expanded(
//               child: isApplied
//                   ? Column(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         Text('${appliedCoupon!.code} applied',
//                             style: theme.textTheme.bodyMedium?.copyWith(
//                                 fontWeight: FontWeight.w600,
//                                 color: AppColors.successDark)),
//                         Text(
//                             'Saving ₹${appliedCoupon!.calculateDiscount(cartTotal).toStringAsFixed(2)}',
//                             style: theme.textTheme.bodySmall
//                                 ?.copyWith(color: AppColors.success)),
//                       ],
//                     )
//                   : Text('Have a coupon code?',
//                       style: theme.textTheme.bodyMedium
//                           ?.copyWith(color: scheme.onSurfaceVariant)),
//             ),
//             if (isApplied)
//               IconButton(
//                 icon: const Icon(Icons.close, size: 18),
//                 color: scheme.onSurfaceVariant,
//                 onPressed: () => onCouponTap(appliedCoupon!.code),
//                 visualDensity: VisualDensity.compact,
//               )
//             else
//               Text('Apply',
//                   style: theme.textTheme.labelMedium?.copyWith(
//                       color: scheme.primary, fontWeight: FontWeight.w600)),
//           ]),
//         ),
//       ),
//     );
//   }
// }
