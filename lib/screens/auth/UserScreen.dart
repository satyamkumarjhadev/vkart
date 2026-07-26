import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:sure_wholesaler/core/routing/app_router.dart';
import 'package:sure_wholesaler/core/routing/app_routes.dart';
import 'package:sure_wholesaler/core/services/notification_service.dart';
import 'package:sure_wholesaler/models/UserModel.dart';
import 'package:sure_wholesaler/notifiers/user_notifier.dart';

class UserScreen extends ConsumerStatefulWidget {
  final String mobileNumber;
  const UserScreen({super.key, required this.mobileNumber});

  @override
  ConsumerState<UserScreen> createState() => _UserScreenState();
}

class _UserScreenState extends ConsumerState<UserScreen> {
  bool _isLoading = false;
  File? _pickedImage;
  final ImagePicker _picker = ImagePicker();

  final _formKey = GlobalKey<FormState>();
  final _userNameController = TextEditingController();
  final _emailController = TextEditingController();
  bool _agreeToTerms = false;

  late TapGestureRecognizer _termsRecognizer;
  late TapGestureRecognizer _privacyRecognizer;

  final RegExp _emailRegExp = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  );

  @override
  void initState() {
    super.initState();
    _termsRecognizer = TapGestureRecognizer()
      ..onTap = () => context.push(AppRoutes.termsAndConditions);
    _privacyRecognizer = TapGestureRecognizer()
      ..onTap = () => context.push(AppRoutes.privacyPolicy);
  }

  Future<void> _pickImage() async {
    final file = await _picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;
    setState(() => _pickedImage = File(file.path));
  }

  Future<void> _saveData() async {
    if (!_formKey.currentState!.validate()) {
      HapticFeedback.vibrate();
      return;
    }

    if (!_agreeToTerms) {
      HapticFeedback.vibrate();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Please accept the Terms & Privacy Policy')),
      );
      return;
    }

    setState(() => _isLoading = true);
    HapticFeedback.lightImpact();

    final user = UserModel(
      usedCoupons: {},
      isProfileCreated: true,
      updatedAt: DateTime.now(),
      createdAt: DateTime.now(),
      userId: FirebaseAuth.instance.currentUser?.uid ?? '',
      userName: _userNameController.text.trim(),
      mobileNo: widget.mobileNumber,
     
      city: "",
      fcmTokens: [],
      email: _emailController.text.trim(),
    );

    try {
      await ref.read(userProvider.notifier).saveUser(user);

      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        await NotificationService.saveUserTokenToFireStore(uid);
      }

      if (!mounted) return;

      AppRouter.markProfileCreated();
      HapticFeedback.mediumImpact();
      context.go(AppRoutes.home);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _userNameController.dispose();
    _emailController.dispose();
    _termsRecognizer.dispose();
    _privacyRecognizer.dispose();
    super.dispose();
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
            top: -100.h,
            right: -100.w,
            child: Container(
              width: 300.w,
              height: 300.w,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.primary.withValues(alpha: 0.05),
              ),
            ),
          ).animate().fadeIn(duration: 800.ms).scale(),

          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 20.h),
                child: Column(
                  children: [
                    // Header
                    Column(
                      children: [
                        Text(
                          'Setup Profile',
                          style: theme.textTheme.displaySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.primary,
                            letterSpacing: -1,
                          ),
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          "Just a few details to get you started",
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ).animate().fadeIn(duration: 600.ms).slideY(begin: -0.1),

                    SizedBox(height: 32.h),

                    // Main Form Card
                    Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          /// 🔹 Profile Image Picker
                          Center(
                            child: GestureDetector(
                              onTap: _pickImage,
                              child: Stack(
                                children: [
                                  Container(
                                    padding: EdgeInsets.all(4.w),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: scheme.primary.withValues(alpha: 0.2),
                                        width: 2,
                                      ),
                                    ),
                                    child: CircleAvatar(
                                      radius: 54.r,
                                      backgroundColor:
                                          scheme.primary.withValues(alpha: 0.05),
                                      backgroundImage: _pickedImage != null
                                          ? FileImage(_pickedImage!)
                                              as ImageProvider
                                          : null,
                                      child: _pickedImage == null
                                          ? Icon(Icons.add_a_photo_outlined,
                                              size: 34.r, color: scheme.primary)
                                          : null,
                                    ),
                                  ),
                                  Positioned(
                                    bottom: 4,
                                    right: 4,
                                    child: Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: scheme.primary,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: scheme.surface, width: 2),
                                      ),
                                      child: Icon(Icons.edit,
                                          size: 14.sp, color: scheme.onPrimary),
                                    ),
                                  ),
                                ],
                              ).animate().scale(
                                  delay: 200.ms, curve: Curves.easeOutBack),
                            ),
                          ),

                          SizedBox(height: 40.h),

                          _buildTextField(
                            label: 'Full Name',
                            hint: 'Enter your full name',
                            controller: _userNameController,
                            icon: Icons.person_outline,
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'Please enter your name'
                                : null,
                          ),

                          SizedBox(height: 20.h),

                          _buildTextField(
                            label: 'Email Address',
                            hint: 'your@email.com',
                            controller: _emailController,
                            icon: Icons.email_outlined,
                            keyboardType: TextInputType.emailAddress,
                            validator: (v) {
                              if (v == null || v.isEmpty) return null;
                              if (!_emailRegExp.hasMatch(v)) {
                                return 'Invalid email';
                              }
                              return null;
                            },
                          ),

                          SizedBox(height: 20.h),

                          _buildTextField(
                            label: 'Mobile Number',
                            hint: widget.mobileNumber,
                            initialValue: widget.mobileNumber,
                            icon: Icons.phone_android_outlined,
                            enabled: false,
                          ),

                          SizedBox(height: 32.h),

                          /// 🔹 Terms Checkbox
                          InkWell(
                            onTap: () =>
                                setState(() => _agreeToTerms = !_agreeToTerms),
                            borderRadius: BorderRadius.circular(12.r),
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: 4.h),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 24.w,
                                    height: 24.w,
                                    child: Checkbox(
                                      value: _agreeToTerms,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(6.r),
                                      ),
                                      onChanged: (v) => setState(
                                          () => _agreeToTerms = v ?? false),
                                    ),
                                  ),
                                  SizedBox(width: 12.w),
                                  Expanded(
                                    child: Text.rich(
                                      TextSpan(
                                        text: 'I agree to the ',
                                        style: theme.textTheme.bodyMedium?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                        children: [
                                          TextSpan(
                                            text: 'Terms',
                                            recognizer: _termsRecognizer,
                                            style: TextStyle(
                                                color: scheme.primary,
                                                fontWeight: FontWeight.w800),
                                          ),
                                          const TextSpan(text: ' & '),
                                          TextSpan(
                                            text: 'Privacy Policy',
                                            recognizer: _privacyRecognizer,
                                            style: TextStyle(
                                                color: scheme.primary,
                                                fontWeight: FontWeight.w800),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          SizedBox(height: 32.h),

                          /// 🔹 Submit Button
                          SizedBox(
                            width: double.infinity,
                            height: 60.h,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: scheme.primary,
                                foregroundColor: scheme.onPrimary,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20.r)),
                              ),
                              onPressed: _isLoading ? null : _saveData,
                              child: _isLoading
                                  ? LoadingAnimationWidget.staggeredDotsWave(
                                      color: scheme.onPrimary,
                                      size: 30,
                                    )
                                  : const Text(
                                      'Complete Setup',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ).animate().fadeIn(delay: 400.ms).shimmer(delay: 2.seconds),

                          SizedBox(height: 24.h),

                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.verified_user_outlined,
                                  size: 16.sp, color: scheme.outline),
                              SizedBox(width: 8.w),
                              Text(
                                'Secure profile creation',
                                style: theme.textTheme.bodySmall
                                    ?.copyWith(color: scheme.outline, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ).animate().fadeIn(delay: 400.ms).slideY(begin: 0.1),
                    SizedBox(height: 40.h),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required String label,
    required String hint,
    String? initialValue,
    TextEditingController? controller,
    IconData? icon,
    TextInputType? keyboardType,
    bool enabled = true,
    String? Function(String?)? validator,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: enabled ? scheme.onSurface : scheme.outline,
            )),
        SizedBox(height: 10.h),
        TextFormField(
          controller: controller,
          initialValue: controller == null ? initialValue : null,
          enabled: enabled,
          keyboardType: keyboardType,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w600,
            color: enabled ? scheme.onSurface : scheme.outline,
          ),
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: icon != null 
                ? Icon(icon, size: 22, color: enabled ? scheme.primary : scheme.outline) 
                : null,
            filled: true,
            fillColor: enabled
                ? scheme.surfaceContainerHighest.withValues(alpha: 0.1)
                : scheme.surfaceContainerHighest.withValues(alpha: 0.4),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20.r),
              borderSide: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.4)),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20.r),
              borderSide: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.2)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20.r),
              borderSide: BorderSide(color: scheme.primary, width: 2),
            ),
            contentPadding: EdgeInsets.symmetric(vertical: 18.h, horizontal: 20.w),
          ),
          validator: validator,
        ),
      ],
    );
  }
}
