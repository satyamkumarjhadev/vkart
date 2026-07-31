import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sure_wholesaler/generics/generic_firestore.dart';

import '../../../core/constants/app_constants.dart';
import '../models/campaign_model.dart';

final campaignRepositoryProvider = Provider<FirestoreRepository<CampaignModel>>(
  (ref) => FirestoreRepository<CampaignModel>(
    collectionPath: AppCollections.productCampaign,
    fromFirestore: (doc) => CampaignModel.fromMap(doc.data() as Map<String, dynamic>, doc.id),
  ),
);

/// Real provider fetching from Firestore (Streaming for real-time updates)
final fetchCampaignProvider = StreamProvider<List<CampaignModel>>((ref) async* {
  final repository = ref.read(campaignRepositoryProvider);

  try {
    await for (final allCampaigns in repository.streamAll(
      orderBy: 'priority',
      descending: false,
    )) {
      if (allCampaigns.isEmpty) {
        yield _getMockCampaigns();
      } else {
        yield allCampaigns;
      }
    }
  } catch (e) {
    // If there's an error (like permission denied or missing index), fallback to mocks
    yield _getMockCampaigns();
  }
});

/// Comprehensive mock data covering all Layouts for development/testing
List<CampaignModel> _getMockCampaigns() {
  return [
    // 1. Hero Layout
    CampaignModel(
      id: "hero_summer",
      priority: 1,
      layout: CampaignLayout.hero,
      type: CampaignType.seasonal,
      targetId: "summer",
      title: "Summer Collection 2025",
      subtitle: "Breezy styles for the heat",
      style: _defaultStyle(
        gradient: [const Color(0xffFF8F00).withValues(alpha: 0.2), const Color(0xffFFC107).withValues(alpha: 0.1)],
        backgroundImage: "https://images.unsplash.com/photo-1542838132-92c53300491e?w=800",
        buttonColor: Colors.black,
        titleColor: Colors.black,
        subtitleColor: Colors.black87,
      ),
      productsIds: ["prod_chair", "prod_headphone", "prod_facewash"],
      action: const ActionConfig(
        type: ActionType.collection,
        id: "summer",
      ),
    ),

    // 2. Coupon Layout
    CampaignModel(
      id: "coupon_first",
      priority: 2,
      layout: CampaignLayout.coupon,
      type: CampaignType.offer,
      targetId: "welcome",
      title: "Get 50% OFF",
      subtitle: "On your first order! Use code WELCOME50",
      style: _defaultStyle(
        gradient: [Colors.purple.shade50, Colors.purple.shade100],
        titleColor: Colors.black,
        subtitleColor: Colors.black87,
        buttonColor: Colors.amber,
      ),
      productsIds: [],
      action: const ActionConfig(
        type: ActionType.offer,
        id: "welcome",
      ),
    ),

    // 3. Grid Layout
    CampaignModel(
      id: "grid_electronics",
      priority: 3,
      type: CampaignType.category,
      targetId: "electronics",
      layout: CampaignLayout.grid,
      title: "Top Electronics",
      subtitle: "Best gadgets for you",
      style: _defaultStyle(
        gradient: [Colors.white, Colors.white],
        titleColor: Colors.black,
        subtitleColor: Colors.grey,
        buttonColor: Colors.indigo,
        productCardColor: Colors.white,
      ),
      productsIds: ["prod_headphone", "prod_chair", "prod_facewash", "prod_chair"],
      action: const ActionConfig(
        type: ActionType.category,
        id: "electronics",
      ),
    ),

    // 4. Split Layout
    CampaignModel(
      id: "split_brand",
      priority: 4,
      type: CampaignType.brand,
      targetId: "nike",
      layout: CampaignLayout.split,
      title: "Nike Originals",
      subtitle: "Unmatched performance",
      style: _defaultStyle(
        gradient: [Colors.grey.shade100, Colors.grey.shade200],
        backgroundImage: "https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=400",
        buttonColor: Colors.orange,
        productCardColor: Colors.grey.shade50,
        titleColor: Colors.black,
        subtitleColor: Colors.black,
      ),
      productsIds: ["prod_chair", "prod_headphone"],
      action: const ActionConfig(
        type: ActionType.brand,
        id: "nike",
      ),
    ),

    // 5. Carousel Layout
    CampaignModel(
      id: "carousel_featured",
      priority: 5,
      type: CampaignType.custom,
      targetId: "featured",
      layout: CampaignLayout.carousel,
      title: "Featured Items",
      style: _defaultStyle(
        gradient: [Colors.indigo.shade50, Colors.indigo.shade100],
        titleColor: Colors.black,
      ),
      productsIds: ["prod_chair", "prod_headphone", "prod_facewash"],
      action: const ActionConfig(
        type: ActionType.productList,
        id: "featured",
      ),
    ),

    // 6. Countdown Layout
    CampaignModel(
      id: "countdown_sale",
      priority: 6,
      type: CampaignType.offer,
      targetId: "flash",
      layout: CampaignLayout.countdown,
      title: "FLASH SALE ENDING SOON",
      style: _defaultStyle(
        gradient: [Colors.red.shade50, Colors.redAccent.shade100.withValues(alpha: 0.2)],
        titleColor: Colors.black,
        subtitleColor: Colors.black,
      ),
      productsIds: ["prod_chair", "prod_headphone"],
      action: const ActionConfig(type: ActionType.offer, id: "flash"),
    ),

    // 7. Bento Layout
    CampaignModel(
      id: "bento_new",
      priority: 7,
      type: CampaignType.custom,
      targetId: "new",
      layout: CampaignLayout.bento,
      title: "New Arrivals",
      style: _defaultStyle(
        gradient: [Colors.teal.shade50, Colors.tealAccent.shade100.withValues(alpha: 0.2)],
        titleColor: Colors.black,
      ),
      productsIds: ["prod_chair", "prod_headphone", "prod_facewash"],
      action: const ActionConfig(type: ActionType.productList, id: "new"),
    ),
  ]..sort((a, b) => a.priority.compareTo(b.priority));
}

/// Helper to create a consistent style for mocks
CampaignStyle _defaultStyle({
  required List<Color> gradient,
  Color buttonColor = Colors.white,
  String backgroundImage = "",
  Color titleColor = Colors.black,
  Color subtitleColor = Colors.black,
  Color productCardColor = Colors.white,
}) {
  return CampaignStyle(
    gradient: gradient,
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: [0.0, 1.0],
    titleColor: titleColor,
    subtitleColor: subtitleColor,
    quoteColor: titleColor.withValues(alpha: 0.9),
    buttonColor: buttonColor,
    productCardColor: productCardColor,
    backgroundImage: backgroundImage,
    borderRadius: 16.0,
    padding: const EdgeInsets.all(16.0),
  );
}
