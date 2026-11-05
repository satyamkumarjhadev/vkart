import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:sure_wholesaler/models/order_model.dart';

class OrderDeliveryTimerWidget extends StatefulWidget {
  final OrderModel order;
  final bool isCompact;

  const OrderDeliveryTimerWidget({
    super.key,
    required this.order,
    this.isCompact = false,
  });

  @override
  State<OrderDeliveryTimerWidget> createState() => _OrderDeliveryTimerWidgetState();
}

class _OrderDeliveryTimerWidgetState extends State<OrderDeliveryTimerWidget> {
  Timer? _timer;
  late Duration _remaining;

  @override
  void initState() {
    super.initState();
    _calculateRemaining();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant OrderDeliveryTimerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.order.status != widget.order.status ||
        oldWidget.order.outForDeliveryAt != widget.order.outForDeliveryAt ||
        oldWidget.order.updatedAt != widget.order.updatedAt) {
      _calculateRemaining();
      _startTimer();
    }
  }

  void _calculateRemaining() {
    if (!widget.order.isOutForDelivery) {
      _remaining = Duration.zero;
      return;
    }

    final startTime = widget.order.effectiveOutForDeliveryAt ?? widget.order.updatedAt;
    final endTime = startTime.add(const Duration(minutes: 30));
    final diff = endTime.difference(DateTime.now());

    _remaining = diff.isNegative ? Duration.zero : diff;
  }

  void _startTimer() {
    _timer?.cancel();
    if (_remaining > Duration.zero && widget.order.isOutForDelivery) {
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        _calculateRemaining();
        if (_remaining <= Duration.zero) {
          timer.cancel();
        }
        if (mounted) {
          setState(() {});
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.order.isOutForDelivery || _remaining <= Duration.zero) {
      return const SizedBox.shrink();
    }

    final minutes = _remaining.inMinutes;
    final seconds = _remaining.inSeconds % 60;
    final timeStr = '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';

    if (widget.isCompact) {
      return Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
        decoration: BoxDecoration(
          color: Colors.orange.shade50,
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(color: Colors.orange.shade300, width: 1.w),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.timer_outlined,
              size: 14.sp,
              color: Colors.orange.shade800,
            ),
            SizedBox(width: 5.w),
            Text(
              timeStr,
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.bold,
                color: Colors.orange.shade900,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(
          color: Colors.orange.shade200,
          width: 1.w,
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.electric_rickshaw_rounded,
            color: Colors.orange.shade800,
            size: 22.sp,
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Text(
              "Out for Delivery",
              style: TextStyle(
                fontSize: 14.sp,
                fontWeight: FontWeight.bold,
                color: Colors.orange.shade900,
              ),
            ),
          ),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
            decoration: BoxDecoration(
              color: Colors.orange.shade600,
              borderRadius: BorderRadius.circular(14.r),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.timer_outlined,
                  color: Colors.white,
                  size: 14.sp,
                ),
                SizedBox(width: 5.w),
                Text(
                  timeStr,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13.sp,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
