import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sure_wholesaler/core/constants/app_constants.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:sure_wholesaler/core/constants/app_colors.dart';
import 'package:sure_wholesaler/core/routing/app_routes.dart';
import 'package:sure_wholesaler/features/wallet/models/wallet_model.dart';
import 'package:sure_wholesaler/features/wallet/models/wallet_transection_model.dart';
import 'package:sure_wholesaler/features/wallet/providers/wallet_providers.dart';
import 'package:sure_wholesaler/widgets/components.dart';
import 'package:sure_wholesaler/widgets/app_loader.dart';

class WalletScreenHome extends ConsumerStatefulWidget {
  const WalletScreenHome({super.key});

  @override
  ConsumerState<WalletScreenHome> createState() => _WalletScreenHomeState();
}

class _WalletScreenHomeState extends ConsumerState<WalletScreenHome> {
  @override
  Widget build(BuildContext context) {
    final authUser = FirebaseAuth.instance.currentUser;

    if (authUser == null) {
      return const Scaffold(
        body: Center(child: Text('Please login to view your wallet')),
      );
    }

    final walletAsync = ref.watch(userWalletProvider(authUser.uid));
    final transactionsAsync =
        ref.watch(userWalletTransactionsProvider(authUser.uid));

    return Scaffold(
      appBar: AppBar(title: const Text('My Wallet')),
      body: walletAsync.when(
        loading: () => const Center(child: AppLoader()),
        error: (err, _) => Center(child: Text('Error: $err')),
        data: (wallet) => CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _buildBalanceCard(wallet)),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 8.h),
                child: Row(
                  children: [
                    Text(
                      'Transactions',
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () =>
                          context.pushNamed(RouteNames.walletTransectionScreen),
                      child: Text(
                        'View All',
                        style: TextStyle(
                          fontSize: 13.sp,
                          color: AppColors.brand100,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            transactionsAsync.when(
              loading: () => const SliverToBoxAdapter(
                child: Center(child: AppLoader()),
              ),
              error: (err, _) =>
                  SliverToBoxAdapter(child: Center(child: Text('Error: $err'))),
              data: (transactions) {
                if (transactions.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Text(
                        'No transactions yet',
                        style: TextStyle(color: Colors.grey, fontSize: 14.sp),
                      ),
                    ),
                  );
                }
                final recent = transactions.take(5).toList();
                return SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) =>
                        _TransactionTile(transaction: recent[index]),
                    childCount: recent.length,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBalanceCard(WalletModel? wallet) {
    final total = wallet?.total ?? 0;
    final reserved = wallet?.reserved ?? 0;
    final available = wallet?.available ?? 0;

    return Container(
      margin: EdgeInsets.all(16.w),
      padding: EdgeInsets.all(24.w),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.brand100, AppColors.priceStrikethrough],
          begin: Alignment.topLeft,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20.r),
        boxShadow: [
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Available Balance',
            style: TextStyle(color: Colors.white70, fontSize: 14.sp),
          ),
          SizedBox(height: 4.h),
          Text(
            '₹$available',
            style: TextStyle(
              color: Colors.white,
              fontSize: 32.sp,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 24.h),
          Row(
            children: [
              _balancePill('Total', total),
              SizedBox(width: 24.w),
              _balancePill('Reserved', reserved, highlight: true),
              Spacer(),
              AppActionChip(
                label: "Add Money",
                icon: Icons.wallet,
                backgroundColor: Colors.white.withValues(alpha: 0.2),
                onTap: () => context.pushNamed(RouteNames.walletCredit),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _balancePill(String label, int amount, {bool highlight = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: highlight ? AppColors.starColor : Colors.white60,
            fontSize: 12.sp,
          ),
        ),
        Text(
          '₹$amount',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16.sp,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _TransactionTile extends StatelessWidget {
  final WalletTransactionModel transaction;
  const _TransactionTile({required this.transaction});

  @override
  Widget build(BuildContext context) {
    final isCredit = transaction.type == TransactionType.credit;
    final isReserve = transaction.type == TransactionType.reserve;
    final dateStr =
        DateFormat('dd MMM yyyy, hh:mm a').format(transaction.createdAt);

    Color iconColor;
    IconData icon;
    if (isCredit) {
      iconColor = AppColors.success;
      icon = Icons.add;
    } else if (isReserve) {
      iconColor = AppColors.warning;
      icon = Icons.lock_outline;
    } else {
      iconColor = AppColors.error;
      icon = Icons.remove;
    }

    final amountPrefix = isCredit ? '+' : '-';

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 16.w, vertical: 6.h),
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: AppColors.grey100),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(10.w),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 18.sp),
          ),
          SizedBox(width: 16.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _sourceLabel(transaction.source),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14.sp,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (transaction.description != null &&
                    transaction.description!.isNotEmpty)
                  Text(
                    transaction.description!,
                    style:
                        TextStyle(fontSize: 11.sp, color: AppColors.grey600),
                  ),
                Text(
                  dateStr,
                  style: TextStyle(fontSize: 11.sp, color: AppColors.grey500),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$amountPrefix₹${transaction.amount}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15.sp,
                  color: iconColor,
                ),
              ),
              Text(
                'Avail: ₹${transaction.availableAfter}',
                style: TextStyle(fontSize: 11.sp, color: Colors.grey),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _sourceLabel(TransactionSource source) {
    switch (source) {
      case TransactionSource.purchase:
        return 'Credits Added';
      case TransactionSource.bonus:
        return 'Bonus Credit';
      case TransactionSource.register:
        return 'Welcome Bonus';
      case TransactionSource.quickDelivery:
        return 'Quick Delivery';
      case TransactionSource.scheduledDelivery:
        return 'Scheduled Delivery Bonus';
      case TransactionSource.admin:
        return 'Admin Adjustment';
      case TransactionSource.subscriptionReserve:
        return 'Subscription Reserved';
      case TransactionSource.subscriptionDeduct:
        return 'Subscription Order';
    }
  }
}
