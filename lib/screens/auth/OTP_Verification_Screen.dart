import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';

import 'package:sure_wholesaler/core/constants/app_constants.dart';
import 'package:sure_wholesaler/core/constants/asset_constants.dart';
import 'package:sure_wholesaler/core/routing/app_router.dart';
import 'package:sure_wholesaler/core/services/notification_service.dart';
import 'package:sure_wholesaler/features/wallet/usages/wallet_usage.dart';
import 'package:sure_wholesaler/services/auth_service.dart';

class OTPVerificationScreen extends StatefulWidget {
  final String mobileNumber;
  final String verificationId;
  final int? resendToken;

  const OTPVerificationScreen({
    super.key,
    required this.mobileNumber,
    required this.verificationId,
    this.resendToken,
  });

  @override
  State<OTPVerificationScreen> createState() => _OTPVerificationScreenState();
}

class _OTPVerificationScreenState extends State<OTPVerificationScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  late String _currentVerificationId;
  int? _currentResendToken;

  final List<TextEditingController> _otpControllers = List.generate(4, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(4, (_) => FocusNode());

  int _secondsRemaining = 60;
  bool _canResend = false;
  bool _isLoading = false;
  late Timer _timer;

  @override
  void initState() {
    super.initState();
    _currentVerificationId = widget.verificationId;
    _currentResendToken = widget.resendToken;
    _startTimer();
  }

  void _startTimer() {
    setState(() {
      _canResend = false;
      _secondsRemaining = 60;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining > 0) {
        if (mounted) setState(() => _secondsRemaining--);
      } else {
        if (mounted) setState(() => _canResend = true);
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    for (var c in _otpControllers) {
      c.dispose();
    }
    for (var f in _focusNodes) {
      f.dispose();
    }
    _timer.cancel();
    super.dispose();
  }

  Widget _buildOTPBox(int index, ColorScheme scheme, ThemeData theme) {
    return SizedBox(
      width: 46.w,
      height: 60.h,
      child: TextField(
        controller: _otpControllers[index],
        focusNode: _focusNodes[index],
        autofocus: index == 0,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        maxLength: 1,
        style: theme.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w900,
          color: scheme.primary,
        ),
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          counterText: '',
          contentPadding: EdgeInsets.zero,
          filled: true,
          fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.2),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16.r),
            borderSide: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.3)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16.r),
            borderSide: BorderSide(color: scheme.primary, width: 2),
          ),
        ),
        onChanged: (value) {
          if (value.isNotEmpty) {
            HapticFeedback.lightImpact();
            if (index < 3) {
              _focusNodes[index + 1].requestFocus();
            } else {
              _focusNodes[index].unfocus();
              _verifyOTP();
            }
          } else if (value.isEmpty && index > 0) {
            _focusNodes[index - 1].requestFocus();
          }
        },
      ),
    ).animate().scale(delay: (50 * index).ms, duration: 400.ms, curve: Curves.easeOutBack);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: scheme.surface,
      body: Stack(
        children: [
          // Background Decor
          Positioned(
            top: -50.h,
            left: -50.w,
            child: Container(
              width: 250.w,
              height: 250.w,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.primary.withValues(alpha: 0.05),
              ),
            ),
          ).animate().fadeIn(duration: 800.ms).scale(),
          Positioned(
            bottom: 100.h,
            right: -80.w,
            child: Container(
              width: 200.w,
              height: 200.w,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.secondary.withValues(alpha: 0.05),
              ),
            ),
          ).animate().fadeIn(duration: 800.ms, delay: 200.ms).scale(),

          SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.topLeft,
                  child: IconButton(
                    onPressed: () => context.pop(),
                    icon: const Icon(Icons.arrow_back_ios_new_rounded),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(horizontal: 24.w),
                      child: Column(
                        children: [
                          // Container(
                          //   padding: EdgeInsets.all(20.w),
                          //   decoration: BoxDecoration(
                          //     shape: BoxShape.circle,
                          //     color: scheme.secondaryContainer.withValues(alpha: 0.2),
                          //   ),
                          //   child: Image.asset(
                          //     AssetConstants.illuMobileApp,
                          //     height: 120.h,
                          //     fit: BoxFit.contain,
                          //   ),
                          // ).animate().fadeIn(duration: 600.ms).scale(curve: Curves.easeOutBack),

                          SizedBox(height: 32.h),

                          Text(
                            'Verify Your Number',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w900,
                              letterSpacing: -1,
                            ),
                          ).animate().fadeIn(delay: 200.ms),

                          SizedBox(height: 12.h),

                          RichText(
                            textAlign: TextAlign.center,
                            text: TextSpan(
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                              children: [
                                const TextSpan(text: 'Enter the 4-digit code sent to\n'),
                                TextSpan(
                                  text: '${AppConfig.phonePrefix} ${widget.mobileNumber}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: scheme.onSurface,
                                    fontSize: 18.sp,
                                  ),
                                ),
                              ],
                            ),
                          ).animate().fadeIn(delay: 300.ms),

                          SizedBox(height: 48.h),

                          // OTP Input Card
                          Container(
                            width: double.infinity,
                            constraints: BoxConstraints(maxWidth: 400.w),
                            padding: EdgeInsets.all(28.w),
                            decoration: BoxDecoration(
                              color: scheme.surface,
                              borderRadius: BorderRadius.circular(32.r),
                              border: Border.all(
                                color: scheme.outlineVariant.withValues(alpha: 0.3),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: scheme.shadow.withValues(alpha: 0.05),
                                  blurRadius: 40,
                                  offset: const Offset(0, 16),
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: List.generate(4, (i) => _buildOTPBox(i, scheme, theme)),
                                ),
                                SizedBox(height: 40.h),
                                SizedBox(
                                  width: double.infinity,
                                  height: 60.h,
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20.r)),
                                      elevation: 0,
                                      backgroundColor: scheme.primary,
                                      foregroundColor: scheme.onPrimary,
                                    ),
                                    onPressed: _isLoading ? null : _verifyOTP,
                                    child: _isLoading
                                        ? LoadingAnimationWidget.staggeredDotsWave(color: scheme.onPrimary, size: 30)
                                        : const Text("Verify & Proceed",
                                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: 0.5)),
                                  ),
                                ).animate().fadeIn(delay: 600.ms).shimmer(delay: 2.seconds),
                              ],
                            ),
                          ).animate().fadeIn(delay: 500.ms).slideY(begin: 0.1),

                          SizedBox(height: 32.h),

                          // Resend Logic
                          AnimatedSwitcher(
                            duration: 300.ms,
                            child: _canResend
                                ? TextButton.icon(
                                    onPressed: _isLoading ? null : _resendOTP,
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: const Text(
                                      "Resend Code",
                                      style: TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                  )
                                : Container(
                                    padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
                                    decoration: BoxDecoration(
                                      color: scheme.surfaceContainerHighest.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(20.r),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          width: 14.w,
                                          height: 14.w,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            value: _secondsRemaining / 50,
                                            color: scheme.primary.withValues(alpha: 0.5),
                                          ),
                                        ),
                                        SizedBox(width: 12.w),
                                        Text(
                                          'Resend in ${_secondsRemaining}s',
                                          style: theme.textTheme.bodyMedium?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                          ).animate().fadeIn(delay: 800.ms),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _verifyOTP() async {
    final otp = _otpControllers.map((c) => c.text).join();
    if (otp.length != 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter all 4 digits')),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final fullNumber = '${AppConfig.phonePrefix}${widget.mobileNumber}';
      final success = await AuthService().verifyOTP(fullNumber, otp);

      if (success) {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          // Additional logic like signup bonus or token saving
          await NotificationService.saveUserTokenToFireStore(user.uid);
          // Note: Wallet bonus usually handled on backend or check isNewUser if available
        }

        HapticFeedback.mediumImpact();
        if (mounted) await context.navigateAfterAuth();
      }
    } catch (e) {
      HapticFeedback.vibrate();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceAll('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _resendOTP() async {
    if (!_canResend) return;

    setState(() => _isLoading = true);

    try {
      final fullNumber = '${AppConfig.phonePrefix}${widget.mobileNumber}';
      await AuthService().sendOTP(fullNumber);

      if (mounted) {
        setState(() => _isLoading = false);
        _startTimer();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('OTP resent successfully')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceAll('Exception: ', ''))),
        );
      }
    }
  }
}
