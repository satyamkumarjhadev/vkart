import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:sure_wholesaler/features/campaign/models/campaign_model.dart';
import 'package:sure_wholesaler/features/campaign/widgets/layouts/campaign_layout_mixin.dart';

import '../../../../widgets/Product_Card_Widget.dart';

class GridCampaignCard extends StatelessWidget with CampaignLayoutMixin {
  final CampaignModel campaign;

  const GridCampaignCard({super.key, required this.campaign});

  @override
  Widget build(BuildContext context) {
    final style = campaign.style;
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
      padding: style.padding,
      decoration: BoxDecoration(
        color: style.productCardColor,
        borderRadius: BorderRadius.circular(style.borderRadius.r),
        border: Border.all(color: style.buttonColor.withValues(alpha: 0.1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      campaign.title,
                      style: TextStyle(
                        color: style.titleColor,
                        fontSize: 18.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (campaign.subtitle != null)
                      Text(
                        campaign.subtitle!,
                        style: TextStyle(
                            color: style.subtitleColor, fontSize: 13.sp),
                      ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => handleAction(context, campaign),
                child: Text("See All",
                    style: TextStyle(
                        color: style.buttonColor, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 8.h,
              crossAxisSpacing: 8.w,
              childAspectRatio:
                  ProductCardWidget.gridWidth / ProductCardWidget.gridHeight,
            ),
            itemCount: campaign.productsIds.length.clamp(0, 8),
            itemBuilder: (context, index) =>
                buildProductItem(campaign.productsIds[index], heroSuffix: campaign.id),
          ),
        ],
      ),
    );
  }
}
