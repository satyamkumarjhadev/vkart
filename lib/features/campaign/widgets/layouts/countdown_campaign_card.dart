import 'package:flutter/material.dart';
import 'package:sure_wholesaler/features/campaign/models/campaign_model.dart';
import 'package:sure_wholesaler/features/campaign/widgets/layouts/campaign_layout_mixin.dart';

class CountdownCampaignCard extends StatelessWidget with CampaignLayoutMixin {
  final CampaignModel campaign;

  const CountdownCampaignCard({super.key, required this.campaign});

  @override
  Widget build(BuildContext context) {
    return buildSectionHeader(context, campaign);
  }
}
