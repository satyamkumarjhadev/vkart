import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:sure_wholesaler/notifiers/coupon_notifier.dart';
import 'package:sure_wholesaler/screens/offer/coupon_card_widget.dart';

class OfferScreen extends ConsumerWidget {
  const OfferScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final couponAsync = ref.watch(couponsStreamProvider);

    return Scaffold( 
      appBar: AppBar(
        title: const Text('Offers & Coupons'),
        centerTitle: true,
      ),
      body: couponAsync.when(
        loading: () => Center(
          child: LoadingAnimationWidget.staggeredDotsWave(
            color: scheme.primary,
            size: 50.sp,
          ),
        ),
        error: (e, _) => Center(
          child: Text('Failed to load offers',
              style: TextStyle(color: scheme.error)),
        ),
        data: (coupons) {
          if (coupons.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.local_offer_outlined,
                      size: 60.sp, color: scheme.outlineVariant),
                  SizedBox(height: 12.h),
                  Text('No offers available',
                      style: TextStyle(color: scheme.onSurfaceVariant)),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: EdgeInsets.symmetric(vertical: 12.h),
            itemCount: coupons.length,
            itemBuilder: (context, index) => CouponCardWidget(
              coupon: coupons[index],
            ),
          );
        },
      ),
    );
  }
}
