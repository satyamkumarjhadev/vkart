import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sure_wholesaler/core/constants/app_constants.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:sure_wholesaler/core/routing/app_routes.dart';

import 'package:sure_wholesaler/firebase/variant_firestore_ds.dart';
import 'package:sure_wholesaler/models/cart_model.dart';
import 'package:sure_wholesaler/models/coupon_model.dart';
import 'package:sure_wholesaler/models/delivery_model.dart';
import 'package:sure_wholesaler/models/pack_variant_model.dart';
import 'package:sure_wholesaler/models/product_model.dart';
import 'package:sure_wholesaler/notifiers/cart_notifier.dart';
import 'package:sure_wholesaler/notifiers/coupon_notifier.dart';
import 'package:sure_wholesaler/notifiers/favorites_notifier.dart';
import 'package:sure_wholesaler/notifiers/product_notifier.dart';
import 'package:sure_wholesaler/notifiers/stock_alert_notifier.dart';
import 'package:sure_wholesaler/screens/favorite_products/favorite_products.dart';
import 'package:sure_wholesaler/screens/product/product_review_widget.dart';
import 'package:sure_wholesaler/widgets/Product_Card_Widget.dart';
import 'package:sure_wholesaler/widgets/product_image_slider.dart';
import 'package:sure_wholesaler/widgets/app_loader.dart';

final isExpandedProvider = StateProvider<bool>((ref) => false);

/// Fetches and attaches variants for a product by its ID.
/// Used by product details screen to ensure variants are always loaded with inventory.
final productWithVariantsProvider =
    FutureProvider.family<ProductModel, ProductModel>((ref, product) async {
  if (product.id == null) return product;

  final warehouseIds = ref.watch(resolvedWarehouseProvider);

  // If variants are already loaded AND they have inventory data attached,
  // we can potentially skip reloading. However, to ensure we have the latest
  // inventory for the CURRENTLY selected warehouses, it's safer to reload
  // if coming from a source that might not have matched the warehouse filter.
  if (product.packVariants.isNotEmpty &&
      product.packVariants.any((v) => v.inventory != null)) {
    // Check if the attached inventory matches one of the current warehouseIds
    final attachedWarehouseId = product.packVariants
        .firstWhere((v) => v.inventory != null)
        .inventory!
        .warehouseId;

    if (warehouseIds.contains(attachedWarehouseId)) {
      return product;
    }
  }

  final variants = warehouseIds.isEmpty
      ? await VariantFirestoreDsImpl().getVariantsByProduct(product.id!).first
      : await VariantFirestoreDsImpl()
          .getVariantsByProductAndWarehouses(product.id!, warehouseIds)
          .first;

  return product.withVariants(variants);
});

class ProductSelectionState {
  final PackVariant? selectedVariant;
  final DeliveryType? selectedDeliveryType;

  const ProductSelectionState({
    this.selectedVariant,
    this.selectedDeliveryType,
  });

  ProductSelectionState copyWith({
    PackVariant? selectedVariant,
    DeliveryType? selectedDeliveryType,
  }) {
    return ProductSelectionState(
      selectedVariant: selectedVariant ?? this.selectedVariant,
      selectedDeliveryType: selectedDeliveryType ?? this.selectedDeliveryType,
    );
  }
}

class ProductSelectionNotifier extends StateNotifier<ProductSelectionState> {
  ProductSelectionNotifier() : super(const ProductSelectionState());

  /// Select variant
  void selectVariant(PackVariant variant) {
    // 🔥 auto reset delivery
    DeliveryType? autoDelivery;

    if (variant.availableDeliveryTypes.length == 1) {
      autoDelivery = variant.availableDeliveryTypes.first;
    }

    state = ProductSelectionState(
      selectedVariant: variant,
      selectedDeliveryType: autoDelivery,
    );
  }

  /// Select delivery
  void selectDelivery(DeliveryType type) {
    state = state.copyWith(selectedDeliveryType: type);
  }
}

class ProductDetails extends ConsumerStatefulWidget {
  final ProductModel product;
  const ProductDetails({super.key, required this.product});

  @override
  ConsumerState<ProductDetails> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends ConsumerState<ProductDetails> {
  PackVariant? _selectedVariant;
  Map<String, String> _selectedAttributes = {};
  DeliveryType? _selectedDeliveryType;
  String? _initializedForId;
  int _quantity = 1;

  void _initVariants(ProductModel product) {
    final id = product.id;
    final activeVariants = product.activePackVariants;

    // Use a unique key for initialization, considering both product ID and variant availability
    final initKey = '${id}_${activeVariants.length}';

    if (id != null &&
        initKey != _initializedForId &&
        activeVariants.isNotEmpty) {
      _initializedForId = initKey;

      // Prefer the first in-stock variant to ensure attributes are visually active by default
      _selectedVariant = activeVariants.firstWhere(
        (v) => v.stock > 0,
        orElse: () => activeVariants.first,
      );

      _selectedAttributes =
          Map<String, String>.from(_selectedVariant!.attributes);
      _quantity = 1;
      _autoSelectDelivery(_selectedVariant!);
    }
  }

  void _autoSelectDelivery(PackVariant variant) {
    final types = variant.availableDeliveryTypes;
    _selectedDeliveryType = types.length == 1 ? types.first : null;
  }

  void _onAttributeTap(String key, String value, List<PackVariant> variants) {
    setState(() {
      _selectedAttributes[key] = value;
      final match =
          _findBestMatch(variants, requiredKey: key, requiredValue: value);
      if (match != null) {
        _selectedVariant = match;
        // Sync _selectedAttributes to the matched variant so subsequent rows
        // reflect its actual attribute keys (handles mismatched schemas).
        _selectedAttributes = Map<String, String>.from(match.attributes);

        _autoSelectDelivery(match);
      }
    });
  }

  /// Returns the variant that must have [requiredKey]==[requiredValue] and
  /// soft-matches as many other currently selected attributes as possible.
  /// Falls back to any in-stock candidate, then any active candidate.
  PackVariant? _findBestMatch(
    List<PackVariant> variants, {
    required String requiredKey,
    required String requiredValue,
  }) {
    // Hard filter: must match the tapped key.
    var candidates = variants
        .where((v) => v.attributes[requiredKey] == requiredValue)
        .toList();
    if (candidates.isEmpty) return null;

    // Prefer in-stock variants.
    final inStock = candidates.where((v) => v.stock > 0).toList();
    if (inStock.isNotEmpty) candidates = inStock;

    // Among candidates, pick the one matching the most other selected attributes.
    PackVariant? best;
    int bestScore = -1;
    for (final v in candidates) {
      final score = _selectedAttributes.entries
          .where((e) => e.key != requiredKey && v.attributes[e.key] == e.value)
          .length;
      if (score > bestScore) {
        bestScore = score;
        best = v;
      }
    }
    return best ?? candidates.first;
  }

  void _addSelectedVariantToCart(ProductModel product) {
    if (_selectedVariant == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a pack size')),
      );
      return;
    }

    if (_selectedVariant!.stock <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This item is currently out of stock')),
      );
      return;
    }

    if (_quantity < _selectedVariant!.moq) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Minimum order quantity for this item is ${_selectedVariant!.moq} packs',
          ),
        ),
      );
      return;
    }

    if (kDebugMode) {
      debugPrint(
        'Adding ${product.name} (Pack of ${_selectedVariant!.packSize} x $_quantity) to cart',
      );
    }

    final types = _selectedVariant!.availableDeliveryTypes;
    if (types.length > 1 && _selectedDeliveryType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a delivery type')),
      );
      return;
    }
    final deliveryType = _selectedDeliveryType ??
        (types.isNotEmpty ? types.first : DeliveryType.quick);
    final warehouseId = _selectedVariant?.inventory?.warehouseId ??
        ref.read(cartProvider).value?.warehouseId ??
        ref.read(resolvedWarehouseProvider).firstOrNull ??
        'default';
    final cartItem = CartItem.fromVariant(
      variant: _selectedVariant!,
      deliveryType: deliveryType,
      warehouseId: warehouseId,
      quantity: _quantity,
    );

    ref.read(cartProvider.notifier).addToCart(
          cartItem,
        );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${product.name} (Pack of ${_selectedVariant!.packSize} x $_quantity) added to cart',
        ),
        action: SnackBarAction(
          label: 'VIEW CART',
          onPressed: () {
            final tab = deliveryType == DeliveryType.scheduled ? 1 : 0;
            context.pushReplacement('${AppRoutes.cart}?tab=$tab');
          },
        ),
      ),
    );
  }

  void _onAddToCart(ProductModel product) {
    _addSelectedVariantToCart(product);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isExpanded = ref.watch(isExpandedProvider);
    final productAsync = ref.watch(productWithVariantsProvider(widget.product));

    return productAsync.when(
      loading: () => Scaffold(
        appBar: _buildAppBar(theme),
        body: const Center(child: AppLoader()),
      ),
      error: (e, _) => Scaffold(
        appBar: _buildAppBar(theme),
        body: Center(child: Text('Failed to load product: $e')),
      ),
      data: (product) {
        _initVariants(product);

        return Scaffold(
          appBar: _buildAppBar(theme),
          body: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildImageSection(theme, product),
                      Padding(
                        padding: EdgeInsets.all(16.w),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildPrimaryInfo(theme, product),
                            SizedBox(height: 16.h),
                            _buildPackVariantSelector(theme, product),
                            if (_selectedVariant != null &&
                                _selectedVariant!.pricingTiers.isNotEmpty) ...[
                              SizedBox(height: 16.h),
                              BulkPricingCard(
                                pricingTiers: _selectedVariant!.pricingTiers,
                                currentQuantity: _quantity,
                                onTierSelected: (tier) {
                                  setState(() {
                                    _quantity = tier.minQty;
                                  });
                                },
                              ),
                            ],
                            Column(
                              children: [
                                _buildDescription(theme, product),
                                _buildTagsWidget(theme, product),
                                _buildSpecificationsTile(theme, product),
                                _buildDetailTable(theme, product)
                              ],
                            )
                          ],
                        ),
                      ),
                      RelatedProductsSection(product: product),

// product review widget
                    ],
                  ),
                ),
              ),
              _buildBottomActionPanel(theme, product),
            ],
          ),
        );
      },
    );
  }

  Widget _buildImageSection(ThemeData theme, ProductModel product) {
    // Use images from the loaded product instance
    final productImages = product.imageUrls;
    final variantImages = _selectedVariant?.imageUrls ?? [];

    // Prepend variant images so they appear first in the slider
    final allImages = {
      ...variantImages,
      ...productImages,
    }.toList();

    return SizedBox(
      height: 320.h,
      child: ProductImageSlider(
        // The key forces the slider to reset to index 0 when the variant changes
        key: ValueKey(_selectedVariant?.id ?? product.id),
        imageUrls: allImages,
      ),
    );
  }

  Widget _buildPrimaryInfo(ThemeData theme, ProductModel product) {
    final displayPrice = _selectedVariant?.price ?? product.price;
    final displayMrp = _selectedVariant?.mrp ?? product.mrp;

    return Container(
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(
          color: theme.colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            product.brandName?.toUpperCase() ?? '',
            style: theme.textTheme.labelSmall,
          ),
          Text(product.name, style: theme.textTheme.headlineSmall),
          SizedBox(height: 8.h),
          Row(
            children: [
              Text(
                '₹${displayPrice.toStringAsFixed(2)}',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(width: 10.w),
              if (displayMrp != null)
                Text(
                  '₹${displayMrp.toStringAsFixed(2)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              const Spacer(),
              _buildDiscountBadge(theme, product),
            ],
          ),
          SizedBox(height: 6.h),
          if (_selectedVariant != null)
            Text(
              // '${_selectedVariant!.packSize} ${product.unit}',

              '${_selectedVariant!.attributes.entries.first.value} ${product.unit}',
              style: theme.textTheme.bodySmall,
            )
          else
            Text('Unit: ${product.unit}', style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }

  Widget _buildPackVariantSelector(ThemeData theme, ProductModel product) {
    final variants = product.activePackVariants;
    if (variants.isEmpty) return const SizedBox.shrink();

    // Collect ordered unique attribute keys across all variants
    final allKeys = <String>[];
    final seenKeys = <String>{};
    for (final v in variants) {
      for (final k in v.attributes.keys) {
        if (seenKeys.add(k)) allKeys.add(k);
      }
    }

    return Container(
      padding: EdgeInsets.all(16.w),
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Choose Options',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 12.h),
          if (allKeys.isEmpty)
            _buildSimpleVariantChips(theme, variants)
          else
            ...allKeys.map((key) => _buildAttributeRow(theme, key, variants)),
          if (_selectedVariant != null) ...[
            SizedBox(height: 4.h),
            _buildSelectedVariantSummary(theme, product),
          ],
          SizedBox(height: 12.h),
          _buildStockStatus(theme, product),
        ],
      ),
    );
  }

  Widget _buildAttributeRow(
      ThemeData theme, String key, List<PackVariant> variants) {
    final allValues = <String>[];
    final seenValues = <String>{};
    for (final v in variants) {
      final val = v.attributes[key];
      if (val != null && seenValues.add(val)) allValues.add(val);
    }
    final selectedValue = _selectedAttributes[key];
    final capitalizedKey = key[0].toUpperCase() + key.substring(1);

    return Padding(
      padding: EdgeInsets.only(bottom: 12.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            capitalizedKey,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          SizedBox(height: 8.h),
          Wrap(
            spacing: 8.w,
            runSpacing: 8.h,
            children: allValues.map((value) {
              final isSelected = selectedValue == value;
              final otherSelections =
                  Map<String, String>.from(_selectedAttributes)..remove(key);
              // An attribute value is always clickable if it exists in any variant.
              // This prevents "dead ends" where a user can't change color because
              // the current size isn't available for that color.
              final exists = variants.any((v) => v.attributes[key] == value);

              // Check compatibility with other current selections for visual styling.
              // (Doesn't check stock here, so user can select out-of-stock items to see status)
              final isCompatible = variants.any((v) =>
                  v.attributes[key] == value &&
                  otherSelections.entries.every((e) {
                    final val = v.attributes[e.key];
                    return val == null || val == e.value;
                  }));

              return GestureDetector(
                onTap:
                    exists ? () => _onAttributeTap(key, value, variants) : null,
                child: Opacity(
                  opacity: isCompatible ? 1.0 : 0.4,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding:
                        EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? theme.colorScheme.primary.withValues(alpha: 0.1)
                          : theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(8.r),
                      border: Border.all(
                        color: isSelected
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outlineVariant,
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    child: Text(
                      value,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSimpleVariantChips(ThemeData theme, List<PackVariant> variants) {
    return Wrap(
      spacing: 10.w,
      runSpacing: 10.h,
      children: variants.map((variant) {
        final isSelected = _selectedVariant?.id == variant.id;
        final isOutOfStock = variant.stock <= 0;
        return GestureDetector(
          onTap: isOutOfStock
              ? null
              : () => setState(() {
                    _selectedVariant = variant;
                    _autoSelectDelivery(variant);
                  }),
          child: Opacity(
            opacity: isOutOfStock ? 0.5 : 1,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
              decoration: BoxDecoration(
                color: isSelected
                    ? theme.colorScheme.primary.withValues(alpha: 0.1)
                    : theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(8.r),
                border: Border.all(
                  color: isSelected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outlineVariant,
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Pack of ${variant.packSize}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected ? theme.colorScheme.primary : null,
                    ),
                  ),
                  if (isOutOfStock) ...[
                    SizedBox(height: 2.h),
                    Text(
                      'Out of Stock',
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: theme.colorScheme.error),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSelectedVariantSummary(ThemeData theme, ProductModel product) {
    final variant = _selectedVariant!;
    return Container(
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(10.r),
        border:
            Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  variant.attributeLabel,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                if (variant.weight != null)
                  Text(
                    '${variant.weight} ${variant.weightUnit}  •  Pack of ${variant.packSize}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                if (variant.moq > 1)
                  Text(
                    'Min. order: ${variant.moq} packs',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '₹${variant.price.toStringAsFixed(2)}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
              if (variant.mrp != null && variant.mrp! > variant.price)
                Text(
                  '₹${variant.mrp!.toStringAsFixed(2)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    decoration: TextDecoration.lineThrough,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStockStatus(ThemeData theme, ProductModel product) {
    final stock = _selectedVariant?.stock ?? product.currentStock;
    final minAlert = _selectedVariant?.minStockAlert ?? product.minStockAlert;
    final isLowStock = stock <= minAlert;
    final isOutOfStock = stock <= 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
          decoration: BoxDecoration(
            color: theme.colorScheme.primary,
            borderRadius: BorderRadius.circular(25.r),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.inventory_2,
                size: 16.sp,
                color: isOutOfStock
                    ? theme.colorScheme.error
                    : isLowStock
                        ? AppColors.warningDark
                        : theme.colorScheme.surface,
              ),
              SizedBox(width: 8.w),
              Text(
                isOutOfStock
                    ? 'Out of Stock'
                    : isLowStock
                        ? 'Only $stock packs left'
                        : 'In Stock ($stock packs)',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 12.sp,
                  color: isOutOfStock
                      ? theme.colorScheme.error
                      : isLowStock
                          ? AppColors.warningDark
                          : theme.colorScheme.surface,
                ),
              ),
            ],
          ),
        ),
        if (isOutOfStock) ...[
          SizedBox(height: 12.h),
          _buildStockAlertButton(theme, product),
        ],
      ],
    );
  }

  Widget _buildStockAlertButton(ThemeData theme, ProductModel product) {
    final productId = product.id ?? '';
    final subscriptionState = ref.watch(isSubscribedProvider(productId));

    return subscriptionState.when(
      loading: () => SizedBox(
        height: 40.h,
        child: const Center(child: AppLoader(strokeWidth: 2)),
      ),
      error: (_, __) => const SizedBox.shrink(),
      data: (isSubscribed) {
        return SizedBox(
          width: double.infinity,
          height: 44.h,
          child: OutlinedButton.icon(
            onPressed: () => _toggleStockAlert(
              isSubscribed,
              productId: productId,
              productName: product.name,
            ),
            icon: Icon(
              isSubscribed
                  ? Icons.notifications_active
                  : Icons.notifications_none,
              size: 20.sp,
            ),
            label: Text(
              isSubscribed
                  ? 'Alert Set - Tap to Remove'
                  : 'Notify When Available',
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: isSubscribed
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurface,
              side: BorderSide(
                color: isSubscribed
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outline,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8.r),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _toggleStockAlert(
    bool isCurrentlySubscribed, {
    required String productId,
    required String productName,
  }) async {
    final notifier = ref.read(userStockAlertsProvider.notifier);

    bool success;
    if (isCurrentlySubscribed) {
      success = await notifier.unsubscribe(productId: productId);
    } else {
      success = await notifier.subscribe(
        productId: productId,
        productName: productName,
      );
    }

    // Refresh the subscription state
    ref.invalidate(isSubscribedProvider(productId));

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success
                ? (isCurrentlySubscribed
                    ? 'Stock alert removed'
                    : 'You\'ll be notified when $productName is back in stock')
                : 'Something went wrong. Please try again.',
          ),
        ),
      );
    }
  }
  //
  // Widget _buildDetailTable(
  //   ThemeData theme,
  //
  //   ProductModel product,
  // ) {
  //   final variant = _selectedVariant;
  //   return Container(
  //     // padding: EdgeInsets.all(16.w),
  //     // decoration: BoxDecoration(
  //     //   color: theme.colorScheme.surface,
  //     //   borderRadius: BorderRadius.circular(14.r),
  //     //   border: Border.all(color: theme.colorScheme.outlineVariant),
  //     // ),
  //     child: Column(
  //       crossAxisAlignment: CrossAxisAlignment.start,
  //       children: [
  //         Row(
  //           children: [
  //             Icon(Icons.inventory_2_outlined,
  //                 size: 18.sp, color: theme.colorScheme.primary),
  //             SizedBox(width: 8.w),
  //             Text('Product Details',
  //                 style: theme.textTheme.titleMedium
  //                     ?.copyWith(fontWeight: FontWeight.w700)),
  //           ],
  //         ),
  //         SizedBox(height: 16.h),
  //         // Product-level fields
  //         _buildDetailRow(theme, 'Product SKU', product.sku),
  //         _buildDivider(theme),
  //         _buildDetailRow(theme, 'Category', product.subCategoryId),
  //         _buildDivider(theme),
  //         _buildDetailRow(theme, 'Brand', product.brandName),
  //         _buildDivider(theme),
  //         _buildDetailRow(theme, 'Supplier', product.supplierId),
  //         _buildDivider(theme),
  //         _buildDetailRow(
  //           theme,
  //           'GST Rate',
  //           product.gstRate.trim().isNotEmpty ? '${product.gstRate}%' : null,
  //         ),
  //         _buildDivider(theme),
  //         _buildDetailRow(theme, 'HSN Code', product.hsnCode),
  //
  //         // Variant-level fields
  //         if (variant != null) ...[
  //           _buildDivider(theme),
  //           _buildDetailRow(theme, 'Variant SKU', variant.sku),
  //           _buildDivider(theme),
  //           _buildDetailRow(theme, 'Pack Size',
  //               'Pack of ${variant.packSize} ${product.unit}'),
  //           if (variant.weight != null) ...[
  //             _buildDivider(theme),
  //             _buildDetailRow(
  //                 theme, 'Weight', '${variant.weight} ${variant.weightUnit}'),
  //           ],
  //           _buildDivider(theme),
  //           _buildDetailRow(
  //             theme,
  //             'Min. Order',
  //             '${variant.moq} pack${variant.moq > 1 ? "s" : ""}',
  //           ),
  //           if (variant.expiryDate != null) ...[
  //             _buildDivider(theme),
  //             _buildDetailRow(theme, 'Expiry', variant.expiryDate),
  //           ],
  //         ],
  //
  //
  //
  //
  //       ],
  //     ),
  //   );
  //
  //
  //
  // }

  Widget _buildDivider(ThemeData theme) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4.h),
      child: Divider(
        height: 1,
        color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
      ),
    );
  }

  Widget _buildDetailTable(
    ThemeData theme,
    ProductModel product,
  ) {
    final variant = _selectedVariant;

    return Container(
      margin: EdgeInsets.symmetric(vertical: 8.h),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: theme.colorScheme.outlineVariant,
        ),
      ),
      child: Theme(
        data: theme.copyWith(
          dividerColor: Colors.transparent,
        ),
        child: ExpansionTile(
          initiallyExpanded: true,
          tilePadding: EdgeInsets.symmetric(
            horizontal: 16.w,
          ),
          childrenPadding: EdgeInsets.only(
            left: 16.w,
            right: 16.w,
            bottom: 16.h,
          ),
          leading: Container(
            padding: EdgeInsets.all(8.w),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(12.r),
            ),
            child: Icon(
              Icons.inventory_2_outlined,
              size: 20.sp,
              color: theme.colorScheme.primary,
            ),
          ),
          title: Text(
            'Product Details',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            "SKU, GST, Brand & variant info",
            style: theme.textTheme.bodySmall,
          ),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildDetailRow(
                  theme,
                  'Product SKU',
                  product.sku,
                ),
                _buildDivider(theme),
                _buildDetailRow(
                  theme,
                  'Category',
                  product.subCategoryId,
                ),
                _buildDivider(theme),
                _buildDetailRow(
                  theme,
                  'Brand',
                  product.brandName,
                ),
                _buildDivider(theme),
                _buildDetailRow(
                  theme,
                  'Supplier',
                  product.supplierId,
                ),
                _buildDivider(theme),
                _buildDetailRow(
                  theme,
                  'GST Rate',
                  product.gstRate.trim().isNotEmpty
                      ? '${product.gstRate}%'
                      : null,
                ),
                _buildDivider(theme),
                _buildDetailRow(
                  theme,
                  'HSN Code',
                  product.hsnCode,
                ),
                if (variant != null) ...[
                  _buildDivider(theme),
                  _buildDetailRow(
                    theme,
                    'Variant SKU',
                    variant.sku,
                  ),
                  _buildDivider(theme),
                  _buildDetailRow(
                    theme,
                    'Pack Size',
                    'Pack of ${variant.packSize} ${product.unit}',
                  ),
                  if (variant.weight != null) ...[
                    _buildDivider(theme),
                    _buildDetailRow(
                      theme,
                      'Weight',
                      '${variant.weight} ${variant.weightUnit}',
                    ),
                  ],
                  _buildDivider(theme),
                  _buildDetailRow(
                    theme,
                    'Min. Order',
                    '${variant.moq} pack${variant.moq > 1 ? "s" : ""}',
                  ),
                  if (variant.expiryDate != null) ...[
                    _buildDivider(theme),
                    _buildDetailRow(
                      theme,
                      'Expiry',
                      variant.expiryDate,
                    ),
                  ],
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(
    ThemeData theme,
    String label,
    String? value,
  ) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 8.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110.w,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8.w),
            child: Text(
              ':',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value?.trim().isNotEmpty == true ? value! : 'N/A',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActionPanel(ThemeData theme, ProductModel product) {
    final displayPrice = _selectedVariant != null
        ? _selectedVariant!.priceForQuantity(_quantity)
        : product.price;

    final types = _selectedVariant?.availableDeliveryTypes ?? [];
    final visibleTypes = types;
    final effectiveSelectedDeliveryType =
        visibleTypes.contains(_selectedDeliveryType)
            ? _selectedDeliveryType
            : null;
    final isReachable =
        _selectedVariant?.inventory != null && visibleTypes.isNotEmpty;
    ref.watch(isFavoriteProvider(product.id!));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final nextSelection = visibleTypes.length == 1
          ? visibleTypes.first
          : (visibleTypes.contains(_selectedDeliveryType)
              ? _selectedDeliveryType
              : null);

      if (nextSelection != _selectedDeliveryType) {
        setState(() => _selectedDeliveryType = nextSelection);
      }
    });

    return Container(
      padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 16.h),
      decoration: BoxDecoration(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Delivery type selector row
          if (visibleTypes.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Row(
                  children: visibleTypes.map((type) {
                    final isSelected = effectiveSelectedDeliveryType == type;
                    final isOnly = visibleTypes.length == 1;
                    return Padding(
                      padding: EdgeInsets.only(right: 8.w),
                      child: GestureDetector(
                        onTap: isOnly
                            ? null
                            : () =>
                                setState(() => _selectedDeliveryType = type),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: EdgeInsets.symmetric(
                            horizontal: 12.w,
                            vertical: 6.h,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? type.color.withValues(alpha: 0.12)
                                : theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(25.r),
                            border: Border.all(
                              color: isSelected
                                  ? type.color
                                  : theme.colorScheme.outlineVariant,
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                type.icon,
                                size: 14.sp,
                                color: isSelected
                                    ? type.color
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                              SizedBox(width: 5.w),
                              Text(
                                type.label,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: isSelected
                                      ? type.color
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              if (isOnly) ...[
                                SizedBox(width: 4.w),
                                Icon(
                                  Icons.check_circle,
                                  size: 13.sp,
                                  color: type.color,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),

                // check if the product is already in favorite list

                Consumer(
                  builder: (context, ref, child) {
                    return IconButton(
                      icon: FavoriteButton(
                        productId: product.id!,
                        size: 28.sp,
                      ),
                      onPressed: () {
                        ref
                            .read(favoritesNotifierProvider.notifier)
                            .toggle(product.id!);
                      },
                    );
                  },
                ),

                // add a toggle button for mark favorite product
              ],
            ),
            SizedBox(height: 10.h),
          ],
          // Price + button row
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '₹${displayPrice.toStringAsFixed(2)}',
                      style: theme.textTheme.titleLarge,
                    ),
                    if (_selectedVariant != null)
                      Text(
                        'Pack of ${_selectedVariant!.packSize}',
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              if (_selectedVariant != null) ...[
                _buildQuantitySelector(theme),
                SizedBox(width: 16.w),
              ],
              SizedBox(
                height: 50.h,
                child: ElevatedButton(
                  onPressed: (isReachable &&
                          _selectedVariant != null &&
                          _selectedVariant!.stock > 0)
                      ? () => _onAddToCart(product)
                      : null,
                  child: Text(!isReachable ? 'Out of Reach' : 'ADD TO CART'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuantitySelector(ThemeData theme) {
    final moq = _selectedVariant?.moq ?? 1;
    final stock = _selectedVariant?.stock ?? 0;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed:
                _quantity <= 1 ? null : () => setState(() => _quantity--),
            icon: const Icon(Icons.remove),
            color: theme.colorScheme.primary,
            iconSize: 20.sp,
          ),
          Text(
            '$_quantity',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          IconButton(
            onPressed:
                _quantity >= stock ? null : () => setState(() => _quantity++),
            icon: const Icon(Icons.add),
            color: theme.colorScheme.primary,
            iconSize: 20.sp,
          ),
        ],
      ),
    );
  }

  Widget _buildDiscountBadge(ThemeData theme, ProductModel product) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(20.r),
      ),
      child: Text(
        '${product.discountPercent?.toStringAsFixed(0) ?? '0'}% OFF',
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onPrimary,
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(ThemeData theme) {
    return AppBar(
      backgroundColor: theme.primaryColor,
      title: const Text('Store Explorer'),
      centerTitle: true,
      actions: [
        Padding(
          padding: const EdgeInsets.all(12.0),
          child: ActionChip(
            label: Text("Reviews"),
            onPressed: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: theme.scaffoldBackgroundColor,
                shape: RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.vertical(top: Radius.circular(20.r)),
                ),
                builder: (context) => DraggableScrollableSheet(
                  initialChildSize: 0.7,
                  minChildSize: 0.5,
                  maxChildSize: 0.95,
                  expand: false,
                  builder: (context, scrollController) => Column(
                    children: [
                      Container(
                        margin: EdgeInsets.symmetric(vertical: 12.h),
                        width: 40.w,
                        height: 4.h,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.outlineVariant,
                          borderRadius: BorderRadius.circular(2.r),
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          controller: scrollController,
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 16.w),
                            child: ProductReviewWidget(
                                productId: widget.product.id!),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        )
      ],
    );
  }

  Widget _buildSpecificationsTile(
    ThemeData theme,
    ProductModel product,
  ) {
    if (product.specifications.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: EdgeInsets.symmetric(vertical: 8.h),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: theme.colorScheme.outlineVariant,
        ),
      ),
      child: Theme(
        data: theme.copyWith(
          dividerColor: Colors.transparent,
        ),
        child: ExpansionTile(
          tilePadding: EdgeInsets.symmetric(horizontal: 16.w),
          childrenPadding: EdgeInsets.only(
            left: 16.w,
            right: 16.w,
            bottom: 14.h,
          ),
          leading: Container(
            padding: EdgeInsets.all(8.w),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(12.r),
            ),
            child: Icon(
              Icons.settings_suggest_rounded,
              color: theme.colorScheme.primary,
            ),
          ),
          title: Text(
            "Specifications",
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            "${product.specifications.length} details",
          ),
          children: [
            _buildSpecifications(theme, product),
          ],
        ),
      ),
    );
  }

  Widget _buildSpecifications(
    ThemeData theme,
    ProductModel product,
  ) {
    return Column(
      children: [
        ...product.specifications.entries.map(
          (e) => _buildDetailRow(
            theme,
            e.key,
            e.value?.toString(),
          ),
        ),
      ],
    );
  }

  Widget _buildDescription(
    ThemeData theme,
    ProductModel product,
  ) {
    if (product.description == null || product.description!.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: EdgeInsets.symmetric(vertical: 8.h),
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: theme.colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.description_outlined,
                size: 22.sp,
                color: theme.colorScheme.primary,
              ),
              SizedBox(width: 8.w),
              Text(
                "Description",
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          Text(
            product.description!,
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTagsWidget(
    ThemeData theme,
    ProductModel product,
  ) {
    if (product.tags.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: EdgeInsets.symmetric(vertical: 8.h),
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: theme.colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.sell_outlined,
                size: 22.sp,
                color: theme.colorScheme.primary,
              ),
              SizedBox(width: 8.w),
              Text(
                "Tags",
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          Wrap(
            spacing: 8.w,
            runSpacing: 8.h,
            children: product.tags.map(
              (tag) {
                return Chip(
                  label: Text(tag),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20.r),
                  ),
                );
              },
            ).toList(),
          ),
        ],
      ),
    );
  }
}

class OfferWidget extends ConsumerWidget {
  final List<String>? offers;

  const OfferWidget({super.key, this.offers});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (offers == null || offers!.isEmpty) return const SizedBox();

    final couponsAsync = ref.watch(couponsByCodesProvider(offers!));

    return couponsAsync.when(
      data: (coupons) {
        if (coupons.isEmpty) return const SizedBox();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
              child: Text(
                'Available Offers',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            Row(
              children: <Widget>[
                ...coupons.map(
                  (coupon) => Padding(
                    padding: const EdgeInsets.all(4.0),
                    child: CouponChip(coupon: coupon),
                  ),
                ),
              ],
            ),
          ],
        );
      },
      loading: () => Padding(
        padding: EdgeInsets.all(16.w),
        child: const Center(child: AppLoader()),
      ),
      error: (e, _) => const SizedBox(),
    );
  }
}

class CouponChip extends ConsumerWidget {
  final CouponModel coupon;

  const CouponChip({super.key, required this.coupon});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ActionChip(
      onPressed: () {
        // the coupon
      },
      label: Text(coupon.code),
    );
  }
}

class RelatedProductsSection extends ConsumerWidget {
  final ProductModel product;

  const RelatedProductsSection({super.key, required this.product});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sameCategoryAsync = ref.watch(relatedProductsProvider(product));
    final sameWarehouseAsync = ref.watch(
      sameWarehouseProductsProvider(product),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ProductRow(
          title: 'More from this category',
          asyncProducts: sameCategoryAsync,
        ),
        _ProductRow(
          title: 'More from this store',
          asyncProducts: sameWarehouseAsync,
        ),
      ],
    );
  }
}

class _ProductRow extends StatelessWidget {
  final String title;
  final AsyncValue<List<ProductModel>> asyncProducts;

  const _ProductRow({required this.title, required this.asyncProducts});

  @override
  Widget build(BuildContext context) {
    return asyncProducts.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (products) {
        if (products.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            SizedBox(
              height: 240.h,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                itemCount: products.length,
                separatorBuilder: (_, __) => SizedBox(width: 12.w),
                itemBuilder: (context, index) => SizedBox(
                  width: 160.w,
                  child: ProductCardWidget(product: products[index]),
                ),
              ),
            ),
            SizedBox(height: 16.h),
          ],
        );
      },
    );
  }
}

class PricingTierWidget extends StatelessWidget {
  final List<PricingTier> pricingTiers;
  final int currentQuantity;
  final void Function(PricingTier tier)? onTierSelected;

  const PricingTierWidget({
    super.key,
    required this.pricingTiers,
    required this.currentQuantity,
    this.onTierSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Find active tier
    PricingTier? activeTier;
    for (var tier in pricingTiers) {
      if (currentQuantity >= tier.minQty) {
        if (activeTier == null || tier.minQty > activeTier.minQty) {
          activeTier = tier;
        }
      }
    }

    return Wrap(
      spacing: 12.w,
      runSpacing: 12.h,
      children: pricingTiers.map((tier) {
        final isSelected = activeTier == tier;

        return InkWell(
          onTap: () => onTierSelected?.call(tier),
          borderRadius: BorderRadius.circular(12.r),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
            decoration: BoxDecoration(
              color: isSelected
                  ? theme.colorScheme.primaryContainer
                  : theme.colorScheme.surfaceVariant.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(
                color: isSelected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outlineVariant,
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(6.r),
                  ),
                  child: Text(
                    "${tier.minQty}+",
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: isSelected
                          ? theme.colorScheme.onPrimary
                          : theme.colorScheme.onSecondaryContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                SizedBox(width: 10.w),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      "₹${tier.price.toStringAsFixed(2)}",
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isSelected ? theme.colorScheme.primary : null,
                      ),
                    ),
                    Text(
                      "/pack",
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class AttributesWidget extends StatelessWidget {
  final Map<String, dynamic> attributes;

  const AttributesWidget({super.key, required this.attributes});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: attributes.entries.map((entry) {
        final key = entry.key;
        final capitalized = key[0].toUpperCase() + key.substring(1);
        return Container(
          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
          decoration: BoxDecoration(
            color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(6.r),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: RichText(
            text: TextSpan(
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurface),
              children: [
                TextSpan(
                  text: '$capitalized: ',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                TextSpan(text: '${entry.value}'),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class BulkPricingCard extends StatelessWidget {
  const BulkPricingCard({
    super.key,
    required this.pricingTiers,
    required this.currentQuantity,
    this.onTierSelected,
  });

  final List<PricingTier> pricingTiers;
  final int currentQuantity;
  final void Function(PricingTier tier)? onTierSelected;

  @override
  Widget build(BuildContext context) {
    if (pricingTiers.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: theme.colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.local_offer_outlined,
                color: theme.colorScheme.primary,
                size: 20.sp,
              ),
              SizedBox(width: 8.w),
              Text(
                'Bulk Pricing',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          Text(
            'Buy more and save more',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          SizedBox(height: 16.h),
          PricingTierWidget(
            pricingTiers: pricingTiers,
            currentQuantity: currentQuantity,
            onTierSelected: onTierSelected,
          ),
        ],
      ),
    );
  }
}
