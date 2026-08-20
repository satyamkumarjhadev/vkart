import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:sure_wholesaler/features/campaign/models/campaign_model.dart';
import 'package:sure_wholesaler/features/campaign/widgets/layouts/campaign_layout_mixin.dart';
import 'package:sure_wholesaler/widgets/image_builder.dart';

import '../../../../widgets/Product_Card_Widget.dart';

class SplitCampaignCard extends StatelessWidget with CampaignLayoutMixin {
  final CampaignModel campaign;

  const SplitCampaignCard({super.key, required this.campaign});

  @override
  Widget build(BuildContext context) {
    final style = campaign.style;
    return Container(
      margin: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: style.productCardColor,
        borderRadius: BorderRadius.circular(style.borderRadius.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: Padding(
                  padding: style.padding,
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
                          style: TextStyle(color: style.subtitleColor, fontSize: 13.sp),
                        ),
                      SizedBox(height: 12.h),
                      ElevatedButton(
                        onPressed: () => handleAction(context, campaign),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: style.buttonColor,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8.r)),
                        ),
                        child: const Text("Shop Now"),
                      ),
                    ],
                  ),
                ),
              ),
              if (style.backgroundImage.isNotEmpty)
                Expanded(
                  flex: 2,
                  child: ClipRRect(
                    borderRadius: BorderRadius.only(
                      topRight: Radius.circular(style.borderRadius.r),
                      bottomRight: Radius.circular(style.borderRadius.r),
                    ),
                    child: ImageBuilder(
                      url: style.backgroundImage,
                      height: 140.h,
                      fit: BoxFit.cover,
                      memCacheHeight: (140.h * 2).toInt(),
                    ),
                  ),
                ),
            ],
          ),
          if (campaign.productsIds.isNotEmpty)
            SizedBox(
              height: ProductCardWidget.gridHeight + 16.h,
              child: ListView.builder(
                padding: EdgeInsets.all(8.w),
                scrollDirection: Axis.horizontal,
                itemCount: campaign.productsIds.length,
                itemBuilder: (context, index) => buildProductItem(campaign.productsIds[index], heroSuffix: campaign.id),
              ),
            ),
        ],
      ),
    );
  }
}
