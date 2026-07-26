import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:sure_wholesaler/core/constants/app_constants.dart';
import 'package:sure_wholesaler/services/razorpay_helper.dart';
import '../../../core/constants/app_colors.dart';
import '../providers/wallet_providers.dart';
import '../models/credit_package_model.dart';
import 'package:sure_wholesaler/widgets/app_loader.dart';

class WalletCreditsScreen extends ConsumerStatefulWidget {
  const WalletCreditsScreen({super.key});

  @override
  ConsumerState<WalletCreditsScreen> createState() =>
      _WalletCreditsScreenState();
}

class _WalletCreditsScreenState extends ConsumerState<WalletCreditsScreen> {
  CreditPackageModel? _selectedPackage;
  bool _isPurchasing = false;
  RazorPayHelper? _razorPay;

  @override
  void initState() {
    super.initState();

    _razorPay = RazorPayHelper(
      onSuccess: _onPaymentSuccess,
      onError: _onPaymentError,
      onExternalWallet: (_) {},
    );
  }

  @override
  void dispose() {
    _razorPay?.dispose();
    super.dispose();
  }

  void _onPackageSelected(CreditPackageModel package) {
    setState(() {
      _selectedPackage = package;
    });
  }

  // ============================================================
  // 🔥 START PAYMENT (REAL)
  // ============================================================

  void _purchasePackage() {
    if (_selectedPackage == null) return;

    final pkg = _selectedPackage!;

    _razorPay?.initiatePayment(
      amount: pkg.price, // ✅ FIXED
      name: AppConfig.appName,
      description: "${pkg.credits + pkg.bonusCredits} Credits",
      prefill: {
        'contact': FirebaseAuth.instance.currentUser?.phoneNumber ?? "",
        'email': FirebaseAuth.instance.currentUser?.email ?? "",
      },
    );
  }

  // ============================================================
  // ✅ PAYMENT SUCCESS
  // ============================================================

  Future<void> _onPaymentSuccess(
    String paymentId,
    String? orderId,
    String? signature,
  ) async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;

      if (uid == null) throw Exception("User not logged in");

      final pkg = _selectedPackage!;

      setState(() => _isPurchasing = true);

      /// 🔥 CREDIT WALLET UPDATE
      await ref.read(walletUsageProvider).purchaseCredits(
            uid: uid,
            credits: pkg.credits + pkg.bonusCredits,
            paymentId: paymentId,
          );

      if (!mounted) return;

      setState(() => _isPurchasing = false);

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Payment Successful'),
          content: Text(
            'You received ${pkg.credits + pkg.bonusCredits} credits.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pop(context);
              },
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (e) {
      setState(() => _isPurchasing = false);

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Error: $e")));
    }
  }

  // ============================================================
  // ❌ PAYMENT ERROR
  // ============================================================

  void _onPaymentError(String error) {
    setState(() => _isPurchasing = false);

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text("Payment Failed: $error")));
  }

  // ============================================================
  // UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final packagesAsync = ref.watch(activeCreditPackagesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Buy Credits')),

      // ============================================================
      // BUY BUTTON
      // ============================================================
      bottomNavigationBar: Container(
        padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 32.h),
        decoration: BoxDecoration(
          color: Colors.transparent,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: ElevatedButton(
          onPressed: (_selectedPackage == null || _isPurchasing)
              ? null
              : _purchasePackage,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.brandSeed,
            foregroundColor: Colors.white,
            minimumSize: Size(double.infinity, 50.h),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(25.r),
            ),
          ),
          child: _isPurchasing
              ? const AppLoader(color: Colors.white)
              : Text(
                  _selectedPackage == null
                      ? 'Select a Package'
                      : 'Buy Now - ₹${_selectedPackage!.price.toStringAsFixed(0)}',
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
        ),
      ),

      // ============================================================
      // PACKAGES GRID
      // ============================================================
      body: packagesAsync.when(
        loading: () => const Center(child: AppLoader()),
        error: (err, _) => Center(child: Text('Error: $err')),
        data: (packages) {
          if (packages.isEmpty) {
            return const Center(child: Text('No credit packages available.'));
          }

          return CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.all(16.w),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 12.w,
                    mainAxisSpacing: 12.h,
                    childAspectRatio: 0.75,
                  ),
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final package = packages[index];
                    final isSelected = _selectedPackage?.id == package.id;

                    return _CreditPackageCard(
                      package: package,
                      isSelected: isSelected,
                      onTap: () => _onPackageSelected(package),
                    );
                  }, childCount: packages.length),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ============================================================
// CARD UI
// ============================================================

class _CreditPackageCard extends StatelessWidget {
  final CreditPackageModel package;
  final bool isSelected;
  final VoidCallback onTap;

  const _CreditPackageCard({
    required this.package,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12.r),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.brandSeed.withValues(alpha: 0.05)
              : Colors.white,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(
            color: isSelected
                ? AppColors.brandSeed
                : Colors.white.withValues(alpha: 0.1),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.monetization_on_rounded,
              color: isSelected ? AppColors.brandSeed : AppColors.grey500,
              size: 24.sp,
            ),
            SizedBox(height: 8.h),
            Text(
              '${package.credits + package.bonusCredits}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16.sp,
                color: AppColors.textPrimary,
              ),
            ),
            Text(
              'Credits',
              style: TextStyle(fontSize: 10.sp, color: AppColors.grey500),
            ),
            SizedBox(height: 8.h),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.brandSeed : AppColors.grey200,
                borderRadius: BorderRadius.circular(8.r),
              ),
              child: Text(
                '₹${package.price.toStringAsFixed(0)}',
                style: TextStyle(
                  color: isSelected ? Colors.white : AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 12.sp,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

