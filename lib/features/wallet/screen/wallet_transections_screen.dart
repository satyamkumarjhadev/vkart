import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sure_wholesaler/core/constants/app_constants.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:sure_wholesaler/core/constants/app_colors.dart';
import 'package:sure_wholesaler/features/wallet/models/wallet_transection_model.dart';
import 'package:sure_wholesaler/features/wallet/providers/wallet_providers.dart';
import 'package:sure_wholesaler/widgets/app_loader.dart';

class WalletTransectionsScreen extends ConsumerStatefulWidget {
  const WalletTransectionsScreen({super.key});

  @override
  ConsumerState<WalletTransectionsScreen> createState() =>
      _WalletTransectionsScreenState();
}

class _WalletTransectionsScreenState
    extends ConsumerState<WalletTransectionsScreen> {
  @override
  Widget build(BuildContext context) {
    final authUser = FirebaseAuth.instance.currentUser;

    if (authUser == null) {
      return const Scaffold(
        backgroundColor: AppColors.brand100,
        body: Center(child: Text('Please login to view transactions')),
      );
    }

    final transactionsAsync = ref.watch(
      userWalletTransactionsProvider(authUser.uid),
    );

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverAppBar(
            title: const Text('Transactions'),
            floating: true,
            snap: true,
          ),
          transactionsAsync.when(
            loading: () => const SliverFillRemaining(
              child: Center(child: AppLoader()),
            ),
            error: (err, _) => SliverFillRemaining(
              child: Center(child: Text('Error fetching transactions: $err')),
            ),
            data: (transactions) {
              if (transactions.isEmpty) {
                return const SliverFillRemaining(
                  child: Center(child: Text('No transactions found')),
                );
              }

              return SliverPadding(
                padding: EdgeInsets.symmetric(vertical: 8.h),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) =>
                        _TransactionTile(transaction: transactions[index]),
                    childCount: transactions.length,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  final WalletTransactionModel transaction;
  const _TransactionTile({required this.transaction});

  @override
  Widget build(BuildContext context) {
    final isCredit = transaction.type == TransactionType.credit;
    final dateStr = DateFormat(
      'dd MMM yyyy, hh:mm a',
    ).format(transaction.createdAt);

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
              color: (isCredit ? AppColors.success : AppColors.error).withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isCredit ? Icons.add : Icons.remove,
              color: isCredit ? AppColors.success : AppColors.error,
              size: 18.sp,
            ),
          ),
          SizedBox(width: 16.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _getSourceLabel(transaction.source),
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
                    style: TextStyle(
                      fontSize: 12.sp,
                      color: AppColors.grey600,
                    ),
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
                '${isCredit ? "+" : "-"}${transaction.amount}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15.sp,
                  color: isCredit ? AppColors.success : AppColors.error,
                ),
              ),
              Text(
                'Bal: ${transaction.balanceAfter}',
                style: TextStyle(fontSize: 11.sp, color: Colors.grey),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _getSourceLabel(TransactionSource source) {
    switch (source) {
      case TransactionSource.admin:
        return 'Admin Adjustment';
      default:
        return 'Wallet Transaction';
    }
  }
}

