import 'package:flutter/material.dart';
import 'package:sure_wholesaler/features/campaign/models/campaign_model.dart';
import 'package:sure_wholesaler/features/campaign/widgets/layouts/campaign_layout_mixin.dart';

class CouponCampaignCard extends StatelessWidget with CampaignLayoutMixin {
  final CampaignModel campaign;

  const CouponCampaignCard({super.key, required this.campaign});

  @override
  Widget build(BuildContext context) {
    return buildSectionHeader(context, campaign);
  }
}
