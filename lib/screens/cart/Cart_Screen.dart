import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:sure_wholesaler/core/routing/app_routes.dart';
import 'package:sure_wholesaler/core/routing/app_router.dart';

import 'package:sure_wholesaler/models/cart_model.dart';
import 'package:sure_wholesaler/models/delivery_model.dart';
import 'package:sure_wholesaler/models/pack_variant_model.dart';
import 'package:sure_wholesaler/models/product_model.dart';
import 'package:sure_wholesaler/screens/product/product_details_screen.dart';
import 'package:sure_wholesaler/notifiers/cart_notifier.dart';
import 'package:sure_wholesaler/notifiers/variant_notifier.dart';
import 'package:sure_wholesaler/screens/orders/Order_Screen.dart';
import 'package:sure_wholesaler/services/warehouse_service.dart';
import 'package:sure_wholesaler/core/constants/asset_constants.dart';
import 'package:sure_wholesaler/widgets/Product_Card_Widget.dart';
import 'package:sure_wholesaler/widgets/app_loader.dart';

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({
    super.key,
    this.initialTabIndex = 0,
    this.subscriptionOnly = false,
    this.embedded = false,
  });

  final int initialTabIndex;
  final bool subscriptionOnly;
  // When true, skips Scaffold/AppBar â€” for embedding inside another tab screen.
  final bool embedded;

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen>
    with SingleTickerProviderStateMixin {
  final Set<String> _itemsPendingDeletion = {};
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 1, // Temporarily reduced from 2
      vsync: this,
      initialIndex: 0,
    );
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        ref.read(selectedTabProvider('cart').notifier).state =
            _tabController.index;
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// Unique key for a cart item (product + variant)
  String _itemKey(CartItem item) => '${item.productId}_${item.packVariantId}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final subscriptionOnly = widget.subscriptionOnly;

    final productsAsync = ref.watch(cartItemsProvider);
    final cartAsync = ref.watch(cartProvider);
    final tabBar = TabBar(
      controller: _tabController,
      dividerColor: Colors.transparent,
      labelPadding: EdgeInsets.symmetric(horizontal: 5.w),
      isScrollable: false,
      tabAlignment: TabAlignment.fill,
      indicatorColor: Colors.transparent,
      unselectedLabelStyle: TextStyle(
        fontSize: 14.sp,
        fontWeight: FontWeight.w500,
      ),
      labelStyle: TextStyle(
        fontSize: 14.sp,
        fontWeight: FontWeight.w700,
      ),
      labelColor: scheme.onPrimary,
      unselectedLabelColor: scheme.onPrimary.withValues(alpha: 0.6),
      indicatorSize: TabBarIndicatorSize.label,
      tabs: [
        // Padding(
        //   padding: const EdgeInsets.all(8.0),
        //   child: TabLabelWidget(
        //       scheme: scheme,
        //       label: 'Quick',
        //       index: 0,
        //       tabKey: 'cart',
        //       fullWidth: true),
        // ),
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: TabLabelWidget(
              scheme: scheme,
              label: 'Scheduled',
              index: 0, // Adjusted index
              tabKey: 'cart',
              fullWidth: true),
        ),
      ],
    );

    final tabContent = productsAsync.when(
      skipLoadingOnReload: true,
      loading: () => const Center(child: AppLoader()),
      error: (e, stacktrace) {
        print("Error loading products for cart: $e");
        print(stacktrace);
        return Center(child: Text("Something went wrong"));
      },
      data: (products) {
        final CartItemModel? cartItemModel = cartAsync.value;
        if (cartItemModel == null) {
          return const Center(child: AppLoader());
        }
        return TabBarView(
          controller: _tabController,
          children: [
            // _buildTabContent(
            //   warehouseItems: cartItemModel.warehouseItems,
            //   products: products,
            //   deliveryType: DeliveryType.quick,
            //   subscriptionOnly: subscriptionOnly,
            //   emptyTitle: subscriptionOnly
            //       ? 'No quick subscription items'
            //       : 'No quick delivery items',
            //   emptySubtitle: subscriptionOnly
            //       ? 'Add quick subscription products to see them here'
            //       : 'Add quick delivery products to see them here',
            // ),
            _buildTabContent(
              warehouseItems: cartItemModel.warehouseItems,
              products: products,
              deliveryType: DeliveryType.scheduled,
              subscriptionOnly: subscriptionOnly,
              emptyTitle: subscriptionOnly
                  ? 'No scheduled subscription items'
                  : 'No scheduled delivery items',
              emptySubtitle: subscriptionOnly
                  ? 'Add scheduled subscription products to see them here'
                  : 'Add scheduled delivery products to see them here',
            ),
          ],
        );
      },
    );

    if (widget.embedded) {
      return Column(
        children: [
          tabBar,
          Expanded(child: tabContent),
        ],
      );
    }

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onPressed: () => context.pushNamed(RouteNames.offers),
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        icon: Icon(Icons.local_offer, color: scheme.onPrimary),
        label: Text("Offers", style: TextStyle(color: scheme.onPrimary)),
      ),
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: theme.appBarTheme.backgroundColor,
        elevation: 0,
        automaticallyImplyActions: false,
        title: Text(subscriptionOnly ? 'Subscription Cart' : 'Cart'),
        bottom: tabBar,
      ),
      body: tabContent,
    );
  }

  Widget _buildTabContent({
    required Map<String, List<CartItem>> warehouseItems,
    required Map<String, ProductModel> products,
    required DeliveryType deliveryType,
    required bool subscriptionOnly,
    required String emptyTitle,
    required String emptySubtitle,
  }) {
    final sections = <String, List<CartItem>>{};
    for (final entry in warehouseItems.entries) {
      final filtered = entry.value.where((item) {
        if (!_itemsPendingDeletion.contains(_itemKey(item))) {
          final matchesDelivery = deliveryType == DeliveryType.quick
              ? item.selectedDeliveryType == null ||
                  item.selectedDeliveryType == DeliveryType.quick
              : item.selectedDeliveryType == DeliveryType.scheduled;

          if (subscriptionOnly) {
            return item.isSubscription && matchesDelivery;
          }
          return !item.isSubscription && matchesDelivery;
        }
        return false;
      }).toList();
      if (filtered.isNotEmpty) sections[entry.key] = filtered;
    }

    if (sections.isEmpty) {
      return _EmptyCartState(title: emptyTitle, subtitle: emptySubtitle);
    }

    return ListView(
      padding: EdgeInsets.symmetric(vertical: 12.h, horizontal: 16.w),
      children: sections.entries
          .map((e) => _WarehouseSection(
                warehouseId: e.key,
                items: e.value,
                products: products,
                deliveryType: deliveryType,
                subscriptionOnly: subscriptionOnly,
                onRemove: _onRemoveItem,
                embedded: widget.embedded,
              ))
          .toList(),
    );
  }

  void _onRemoveItem(CartItem item) {
    final key = _itemKey(item);
    setState(() {
      _itemsPendingDeletion.add(key);
    });

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context)
        .showSnackBar(
          SnackBar(
            content: const Text("Item removed from your cart"),
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: "UNDO",
              onPressed: () {
                setState(() {
                  _itemsPendingDeletion.remove(key);
                });
              },
            ),
          ),
        )
        .closed
        .then((reason) {
      if (reason != SnackBarClosedReason.action &&
          mounted &&
          _itemsPendingDeletion.contains(key)) {
        ref.read(cartProvider.notifier).removeFromCart(item);
        setState(() {
          _itemsPendingDeletion.remove(key);
        });
      }
    });
  }
}

class _EmptyCartState extends StatelessWidget {
  const _EmptyCartState({
    this.title = 'Your cart is empty',
    this.subtitle = 'Add items to get started',
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 28.w),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: 26.w,
            vertical: 32.h,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30.r),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                AssetConstants.illuShoppingCart,
                height: 140.h,
                fit: BoxFit.contain,
              ),

              SizedBox(height: 24.h),

              /// Title
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),

              SizedBox(height: 10.h),

              /// Subtitle
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),

              SizedBox(height: 28.h),
            ],
          ),
        ),
      ),
    );
  }
}

class _WarehouseSection extends ConsumerWidget {
  const _WarehouseSection({
    required this.warehouseId,
    required this.items,
    required this.products,
    required this.deliveryType,
    required this.subscriptionOnly,
    required this.onRemove,
    required this.embedded,
  });

  final String warehouseId;
  final List<CartItem> items;
  final Map<String, ProductModel> products;
  final DeliveryType deliveryType;
  final bool subscriptionOnly;
  final void Function(CartItem) onRemove;
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = Theme.of(context).colorScheme;

    final warehouses = ref.watch(activeWarehousesProvider).asData?.value ?? [];
    final warehouse = warehouses.where((w) => w.id == warehouseId).firstOrNull;
    final label = warehouse?.name ??
        (warehouseId == 'default'
            ? 'Main Store'
            : 'Store #${warehouseId.length > 6 ? warehouseId.substring(warehouseId.length - 6) : warehouseId}');

    return Container(
      margin: EdgeInsets.only(bottom: 16.h),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12.r),
        border:
            Border.all(color: scheme.outlineVariant.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(12.r),
                topRight: Radius.circular(12.r),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.warehouse_outlined,
                    size: 16.sp, color: scheme.onPrimaryContainer),
                SizedBox(width: 8.w),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '${items.length} item${items.length == 1 ? '' : 's'}',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onPrimaryContainer),
                ),
              ],
            ),
          ),
          Column(
            children: items.map((item) {
              final product = products[item.productId];
              if (product == null) return const SizedBox.shrink();
              return _CartItemTile(
                item: item,
                product: product,
                onRemove: () => onRemove(item),
              );
            }).toList(),
          ),
          Builder(
            builder: (context) {
              double total = 0;
              final checkoutProducts = <ProductModel>[];
              for (final item in items) {
                final product = products[item.productId];
                if (product == null) continue;
                final variant = product.getPackVariant(item.packVariantId);
                final unitPrice =
                    variant?.priceForQuantity(item.quantity) ?? product.price;
                total += unitPrice * item.quantity;
                if (!checkoutProducts.any((p) => p.id == product.id)) {
                  checkoutProducts.add(product);
                }
              }

              if (checkoutProducts.isEmpty) return const SizedBox.shrink();

              return _CheckoutBar(
                total: total,
                products: checkoutProducts,
                warehouseId: warehouseId,
                deliveryType: deliveryType,
                subscriptionOnly: subscriptionOnly,
                embedded: embedded,
              );
            },
          ),
        ],
      ),
    );
  }
}
class _CartItemTile extends ConsumerWidget {
  const _CartItemTile({
    required this.item,
    required this.product,
    required this.onRemove,
  });

  final CartItem item;
  final ProductModel product;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final cartNotifier = ref.read(cartProvider.notifier);
    final variantsAsync = ref.watch(
      variantsByWarehouseProvider(
        (productId: item.productId, warehouseId: item.warehouseId),
      ),
    );
    final warehouseVariant = variantsAsync.asData?.value.firstWhere(
          (variant) => variant.id == item.packVariantId,
          orElse: () =>
              product.getPackVariant(item.packVariantId) ??
              PackVariant.placeholder(item.productId),
        ) ??
        product.getPackVariant(item.packVariantId);
    final variant = warehouseVariant;

    final stock = variant?.stock ?? 0;
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: ProductCardWidget(
        product: product,
        layout: ProductCardLayout.list,
        removeButton: InkWell(
          borderRadius: BorderRadius.circular(999.r),
          onTap: onRemove,
          child: Container(
            padding: EdgeInsets.all(6.w),
            decoration: BoxDecoration(
              color: scheme.errorContainer.withValues(alpha: 0.6),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.close_rounded,
              size: 18.sp,
              color: scheme.error,
            ),
          ),
        ),
        variant: variant,
        quantity: item.quantity,
        heroTag: product.id,
        showDeliveryChips: false,
        onTierSelected: (tier) {
          // Set quantity to the minimum required for this tier
          cartNotifier.updateQuantity(item.copyWith(quantity: tier.minQty));
        },
        footer: item.isSubscription
            ? Container(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(999.r),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.autorenew_rounded,
                      size: 14.sp,
                      color: scheme.onPrimaryContainer,
                    ),
                    SizedBox(width: 5.w),
                    Text(
                      'Subscription Item',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              )
            : null,
        trailing: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SizedBox(height: 10.h),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 6.h),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16.r),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(999.r),
                    onTap: item.quantity == 1
                        ? null
                        : () => cartNotifier.decrementQuantity(item),
                    child: Icon(
                      Icons.remove_circle_outline_rounded,
                      size: 22.sp,
                      color:
                          item.quantity == 1 ? scheme.outline : scheme.primary,
                    ),
                  ),
                  SizedBox(width: 10.w),
                  Text(
                    item.quantity.toString(),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(width: 10.w),
                  InkWell(
                    borderRadius: BorderRadius.circular(999.r),
                    onTap: () {
                      if (item.quantity < stock) {
                        cartNotifier.incrementQuantity(item);
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text('Only available stock can be added'),
                          ),
                        );
                      }
                    },
                    child: Icon(
                      Icons.add_circle_rounded,
                      size: 22.sp,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}


// class _CartItemTile extends ConsumerWidget {
//   const _CartItemTile({
//     required this.item,
//     required this.product,
//     required this.onRemove,
//   });

//   final CartItem item;
//   final ProductModel product;
//   final VoidCallback onRemove;

//   @override
//   Widget build(BuildContext context, WidgetRef ref) {
//     final theme = Theme.of(context);
//     final scheme = theme.colorScheme;

//     final cartNotifier = ref.read(cartProvider.notifier);
//     final variantsAsync = ref.watch(
//       variantsByWarehouseProvider(
//         (productId: item.productId, warehouseId: item.warehouseId),
//       ),
//     );
//     final warehouseVariant = variantsAsync.asData?.value.firstWhere(
//           (variant) => variant.id == item.packVariantId,
//           orElse: () =>
//               product.getPackVariant(item.packVariantId) ??
//               PackVariant.placeholder(item.productId),
//         ) ??
//         product.getPackVariant(item.packVariantId);
//     final variant = warehouseVariant;

//     final price = variant?.priceForQuantity(item.quantity) ?? product.price;

//     final mrp = variant?.mrp ?? (variant?.price ?? product.price);

//     final stock = variant?.stock ?? 0;

//     final packLabel =
//         variant != null ? 'Pack of ${variant.packSize}' : product.unit;

//     final total = price * item.quantity;

//     return InkWell(
//       borderRadius: BorderRadius.circular(24.r),
//       onTap: () => context.goToProductDetails(product),
//       child: Container(
//         margin: EdgeInsets.only(bottom: 14.h),
//         padding: EdgeInsets.all(14.w),
//         decoration: BoxDecoration(
//           color: theme.canvasColor,
//           borderRadius: BorderRadius.circular(24.r),
//           border: Border.all(
//             color: scheme.outlineVariant.withOpacity(0.15),
//           ),
//         ),
//         child: Column(
//           children: [
//             Row(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 /// Product Image
//                 Hero(
//                   tag: product.id!,
//                   child: Container(
//                     width: 90.w,
//                     height: 90.w,
//                     decoration: BoxDecoration(
//                       color: scheme.surfaceContainerHighest,
//                       borderRadius: BorderRadius.circular(20.r),
//                     ),
//                     child: product.imageUrls.isNotEmpty
//                         ? ClipRRect(
//                             borderRadius: BorderRadius.circular(20.r),
//                             child: Image.network(
//                               product.imageUrls.first,
//                               fit: BoxFit.cover,
//                               errorBuilder: (_, __, ___) => Icon(
//                                 Icons.image_outlined,
//                                 color: scheme.onSurfaceVariant,
//                               ),
//                             ),
//                           )
//                         : Icon(
//                             Icons.image_outlined,
//                             color: scheme.onSurfaceVariant,
//                           ),
//                   ),
//                 ),

//                 SizedBox(width: 14.w),

//                 /// Product Info
//                 Expanded(
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       /// Product Name
//                       Text(
//                         product.name,
//                         maxLines: 2,
//                         overflow: TextOverflow.ellipsis,
//                         style: theme.textTheme.titleSmall?.copyWith(
//                           fontWeight: FontWeight.w700,
//                         ),
//                       ),

//                       SizedBox(height: 6.h),

//                       /// Pack Info
//                       Container(
//                         padding: EdgeInsets.symmetric(
//                           horizontal: 10.w,
//                           vertical: 5.h,
//                         ),
//                         decoration: BoxDecoration(
//                           color: scheme.primary.withOpacity(0.08),
//                           borderRadius: BorderRadius.circular(999.r),
//                         ),
//                         child: Text(
//                           packLabel,
//                           style: theme.textTheme.labelSmall?.copyWith(
//                             color: scheme.primary,
//                             fontWeight: FontWeight.w700,
//                           ),
//                         ),
//                       ),

//                       SizedBox(height: 10.h),

//                       /// Price
//                       Row(
//                         children: [
//                           Text(
//                             '₹${price.toStringAsFixed(2)}',
//                             style: theme.textTheme.titleMedium?.copyWith(
//                               fontWeight: FontWeight.bold,
//                               color: scheme.primary,
//                             ),
//                           ),
//                           SizedBox(width: 8.w),
//                           if (mrp > price)
//                             Text(
//                               '₹${mrp.toStringAsFixed(2)}',
//                               style: theme.textTheme.bodySmall?.copyWith(
//                                 decoration: TextDecoration.lineThrough,
//                                 color: scheme.onSurfaceVariant,
//                               ),
//                             ),
//                         ],
//                       ),

//                       SizedBox(height: 6.h),

//                       /// Total
//                       Text(
//                         'Total: ₹${total.toStringAsFixed(2)}',
//                         style: theme.textTheme.bodySmall?.copyWith(
//                           fontWeight: FontWeight.w600,
//                         ),
//                       ),

//                       SizedBox(height: 10.h),

//                       /// Subscription
//                       if (item.isSubscription)
//                         Container(
//                           padding: EdgeInsets.symmetric(
//                             horizontal: 10.w,
//                             vertical: 5.h,
//                           ),
//                           decoration: BoxDecoration(
//                             color: scheme.primaryContainer,
//                             borderRadius: BorderRadius.circular(999.r),
//                           ),
//                           child: Row(
//                             mainAxisSize: MainAxisSize.min,
//                             children: [
//                               Icon(
//                                 Icons.autorenew_rounded,
//                                 size: 14.sp,
//                                 color: scheme.onPrimaryContainer,
//                               ),
//                               SizedBox(width: 5.w),
//                               Text(
//                                 'Subscription Item',
//                                 style: theme.textTheme.labelSmall?.copyWith(
//                                   color: scheme.onPrimaryContainer,
//                                   fontWeight: FontWeight.w700,
//                                 ),
//                               ),
//                             ],
//                           ),
//                         ),

//                       SizedBox(height: 10.h),

//                       if (variant != null &&
//                           variant.pricingTiers.isNotEmpty) ...[
//                         BulkPricingCard(
//                           pricingTiers: variant.pricingTiers,
//                           currentQuantity: item.quantity,
//                           onTierSelected: (tier) async {
//                             final updated =
//                                 item.copyWith(quantity: tier.minQty);
//                             await ref
//                                 .read(cartProvider.notifier)
//                                 .updateQuantity(updated);
//                           },
//                         ),
//                         SizedBox(height: 10.h),
//                       ],
//                     ],
//                   ),
//                 ),

//                 SizedBox(width: 8.w),

//                 /// Right Side Actions
//                 Column(
//                   crossAxisAlignment: CrossAxisAlignment.end,
//                   mainAxisAlignment: MainAxisAlignment.center,
//                   children: [
//                     /// Remove Button
//                     InkWell(
//                       borderRadius: BorderRadius.circular(999.r),
//                       onTap: onRemove,
//                       child: Container(
//                         padding: EdgeInsets.all(6.w),
//                         decoration: BoxDecoration(
//                           color: scheme.errorContainer.withOpacity(0.6),
//                           shape: BoxShape.circle,
//                         ),
//                         child: Icon(
//                           Icons.close_rounded,
//                           size: 18.sp,
//                           color: scheme.error,
//                         ),
//                       ),
//                     ),

//                     SizedBox(height: 10.h),

//                     /// Quantity Selector
//                     Container(
//                       padding: EdgeInsets.symmetric(
//                         horizontal: 8.w,
//                         vertical: 6.h,
//                       ),
//                       decoration: BoxDecoration(
//                         color: scheme.surfaceContainerHighest,
//                         borderRadius: BorderRadius.circular(16.r),
//                       ),
//                       child: Row(
//                         mainAxisSize: MainAxisSize.min,
//                         children: [
//                           InkWell(
//                             borderRadius: BorderRadius.circular(999.r),
//                             onTap: item.quantity == 1
//                                 ? null
//                                 : () => cartNotifier.decrementQuantity(item),
//                             child: Icon(
//                               Icons.remove_circle_outline_rounded,
//                               size: 22.sp,
//                               color: item.quantity == 1
//                                   ? scheme.outline
//                                   : scheme.primary,
//                             ),
//                           ),
//                           SizedBox(width: 10.w),
//                           Text(
//                             item.quantity.toString(),
//                             style: theme.textTheme.titleSmall?.copyWith(
//                               fontWeight: FontWeight.bold,
//                             ),
//                           ),
//                           SizedBox(width: 10.w),
//                           InkWell(
//                             borderRadius: BorderRadius.circular(999.r),
//                             onTap: () {
//                               if (item.quantity < stock) {
//                                 cartNotifier.incrementQuantity(item);
//                               } else {
//                                 ScaffoldMessenger.of(context).showSnackBar(
//                                   SnackBar(
//                                     behavior: SnackBarBehavior.floating,
//                                     content: Text(
//                                       'Only $stock packs available',
//                                     ),
//                                   ),
//                                 );
//                               }
//                             },
//                             child: Icon(
//                               Icons.add_circle_rounded,
//                               size: 22.sp,
//                               color: scheme.primary,
//                             ),
//                           ),
//                         ],
//                       ),
//                     ),
//                   ],
//                 ),
//               ],
//             ),

//             /// Delivery Type
//             _DeliveryTypeRow(
//               item: item,
//               variant: variant,
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }

class _DeliveryTypeRow extends ConsumerWidget {
  const _DeliveryTypeRow({required this.item, required this.variant});

  final CartItem item;
  final PackVariant? variant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final types = variant?.availableDeliveryTypes ?? [];
    if (types.length <= 1) return const SizedBox.shrink();

    final theme = Theme.of(context);

    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      SizedBox(width: 10.w),
      ...types.map((type) {
        final isSelected = item.selectedDeliveryType == type;
        return GestureDetector(
          onTap: () async {
            if (isSelected) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  margin: EdgeInsets.all(16.w),
                  elevation: 0,
                  backgroundColor: Colors.transparent,
                  content: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 16.w,
                      vertical: 14.h,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(18.r),
                      border: Border.all(
                        color: Theme.of(context)
                            .colorScheme
                            .outlineVariant
                            .withValues(alpha: 0.2),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: EdgeInsets.all(8.w),
                          decoration: BoxDecoration(
                            color: type.color.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.check_circle_outline_rounded,
                            color: type.color,
                            size: 20.sp,
                          ),
                        ),
                        SizedBox(width: 12.w),
                        Expanded(
                          child: Text(
                            "Already set to ${type.label} delivery",
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  duration: const Duration(seconds: 2),
                ),
              );
              return;
            }

            final updated = item.copyWith(selectedDeliveryType: type);
            final success = await ref
                .read(cartProvider.notifier)
                .updateDeliveryType(updated);

            if (!context.mounted) return;

            final isSuccess = success;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                margin: EdgeInsets.all(16.w),
                elevation: 0,
                backgroundColor: Colors.transparent,
                content: Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(18.r),
                    border: Border.all(
                      color: Theme.of(context)
                          .colorScheme
                          .outlineVariant
                          .withValues(alpha: 0.2),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: EdgeInsets.all(8.w),
                        decoration: BoxDecoration(
                          color: (isSuccess
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).colorScheme.error)
                              .withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isSuccess
                              ? Icons.swap_horiz_rounded
                              : Icons.block_rounded,
                          color: isSuccess
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.error,
                          size: 20.sp,
                        ),
                      ),
                      SizedBox(width: 12.w),
                      Expanded(
                        child: Text(
                          isSuccess
                              ? "Item moved to ${type.label} delivery"
                              : "${type.label} delivery not available for this item",
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.onSurface,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
                duration: const Duration(seconds: 2),
              ),
            );
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
            decoration: BoxDecoration(
              color: isSelected
                  ? type.color.withValues(alpha: 0.12)
                  : theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(15.r),
              border: Border.all(
                color:
                    isSelected ? type.color : theme.colorScheme.outlineVariant,
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(type.icon,
                    size: 25.sp,
                    color: isSelected
                        ? type.color
                        : theme.colorScheme.onSurfaceVariant),
                SizedBox(width: 3.w),
                Text(
                  type.label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isSelected
                        ? type.color
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    ]);
  }
}

class _CheckoutBar extends StatelessWidget {
  const _CheckoutBar({
    required this.total,
    required this.products,
    required this.warehouseId,
    required this.deliveryType,
    required this.subscriptionOnly,
    required this.embedded,
  });

  final double total;
  final List<ProductModel> products;
  final String warehouseId;
  final DeliveryType deliveryType;
  final bool subscriptionOnly;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return SafeArea(
      top: false,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
        decoration: BoxDecoration(
          color: scheme.surface,
          border: embedded
              ? Border(top: BorderSide(color: scheme.outlineVariant))
              : null,
        ),
        child: Row(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Total', style: theme.textTheme.bodySmall),
                Text(
                  '₹${total.toStringAsFixed(2)}',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            SizedBox(width: 16.w),
            Expanded(
              child: ElevatedButton(
                onPressed: () => context.pushNamed(
                  RouteNames.checkoutScreen,
                  queryParameters: {
                    'warehouseId': warehouseId,
                    'deliveryType': deliveryType.name,
                    'isSubscription': subscriptionOnly.toString(),
                  },
                  extra: products,
                ),
                style: ElevatedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25.r)),
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  minimumSize: Size(double.infinity, 44.h),
                ),
                child: const Text('Checkout'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
