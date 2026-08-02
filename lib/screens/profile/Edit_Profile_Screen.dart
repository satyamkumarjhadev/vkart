import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:flutter_animate/flutter_animate.dart';

import 'package:sure_wholesaler/models/UserModel.dart';
import 'package:sure_wholesaler/notifiers/user_notifier.dart';

class EditProfileFormWidget extends ConsumerStatefulWidget {
  const EditProfileFormWidget({super.key});

  @override
  ConsumerState<EditProfileFormWidget> createState() => _EditProfileFormWidgetState();
}

class _EditProfileFormWidgetState extends ConsumerState<EditProfileFormWidget> {
  final _formKey = GlobalKey<FormState>();

  final _userNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _mobileController = TextEditingController();

  bool _isLoading = false;

  UserModel? currentUser;

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    final user = ref.read(userProvider).value;

    if (user != null && mounted) {
      currentUser = user;

      _userNameController.text = user.userName;
      _emailController.text = user.email;
      _mobileController.text = user.mobileNo;

      setState(() {});
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final notifier = ref.read(userProvider.notifier);

    // ⚡ Performance Fix: Trigger the update but don't block the UI unnecessarily
    // since we implemented Optimistic Updates in the Notifier.
    final saveFuture = notifier.updateUser(
      userName: _userNameController.text.trim(),
      email: _emailController.text.trim(),
      mobileNo: _mobileController.text.trim(),
    );

    // Show success immediately (Optimistic UI)
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          backgroundColor: Colors.green.shade800,
          content: const Text("Profile updated successfully", style: TextStyle(fontWeight: FontWeight.bold)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16.r),
          ),
        ),
      );
      Navigator.pop(context);
    }

    // Wait for actual network result in background to handle errors if any
    await saveFuture;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: scheme.surface,
      body: CustomScrollView(
        slivers: [
          /// ─────────────────────────────────────────────
          /// APP BAR
          /// ─────────────────────────────────────────────
          SliverAppBar(
            expandedHeight: 240.h,
            pinned: true,
            elevation: 0,
            backgroundColor: scheme.surface,
            surfaceTintColor: Colors.transparent,
            leading: Padding(
              padding: EdgeInsets.only(left: 12.w),
              child: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back_ios_new_rounded),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.parallax,
              background: Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          scheme.primary.withValues(alpha: 0.1),
                          scheme.secondary.withValues(alpha: 0.05),
                        ],
                      ),
                      borderRadius: BorderRadius.only(
                        bottomLeft: Radius.circular(40.r),
                        bottomRight: Radius.circular(40.r),
                      ),
                    ),
                  ),
                  SafeArea(
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            height: 80.w,
                            width: 80.w,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: scheme.surface,
                              boxShadow: [
                                BoxShadow(
                                  color: scheme.primary.withValues(alpha: 0.1),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                )
                              ],
                              border: Border.all(
                                color: scheme.primary.withValues(alpha: 0.2),
                                width: 2,
                              ),
                            ),
                            child: Icon(
                              Icons.person_rounded,
                              color: scheme.primary,
                              size: 44.sp,
                            ),
                          ).animate().scale(curve: Curves.easeOutBack),
                          SizedBox(height: 16.h),
                          Text(
                            "Edit Profile",
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5,
                            ),
                          ).animate().fadeIn(delay: 200.ms),
                          SizedBox(height: 4.h),
                          Text(
                            "Keep your details up to date",
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ).animate().fadeIn(delay: 300.ms),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          /// ─────────────────────────────────────────────
          /// FORM SECTION
          /// ─────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(24.w, 32.h, 24.w, 40.h),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    _buildTextField(
                      label: 'Full Name',
                      hint: 'Enter your full name',
                      enabled: true,
                      controller: _userNameController,
                      icon: Icons.person_outline_rounded,
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Please enter your full name';
                        }
                        return null;
                      },
                    ),

                    SizedBox(height: 20.h),

                    _buildTextField(
                      label: 'Email Address',
                      hint: 'your@email.com',
                      enabled: true,
                      controller: _emailController,
                      icon: Icons.email_outlined,
                      keyboardType: TextInputType.emailAddress,
                    ),

                    SizedBox(height: 20.h),

                    _buildTextField(
                      label: 'Mobile Number',
                      hint: 'Your mobile number',
                      enabled: false,
                      controller: _mobileController,
                      icon: Icons.phone_android_rounded,
                    ),

                    SizedBox(height: 48.h),

                    /// SAVE BUTTON
                    SizedBox(
                      width: double.infinity,
                      height: 60.h,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          elevation: 0,
                          backgroundColor: scheme.primary,
                          foregroundColor: scheme.onPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20.r),
                          ),
                        ),
                        onPressed: _isLoading ? null : _save,
                        child: _isLoading
                            ? LoadingAnimationWidget.staggeredDotsWave(
                                color: scheme.onPrimary,
                                size: 30,
                              )
                            : Text(
                                'Save Changes',
                                style: TextStyle(
                                  fontSize: 18.sp,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                ),
                              ),
                      ),
                    ).animate().fadeIn(delay: 400.ms).shimmer(delay: 2.seconds),

                    SizedBox(height: 24.h),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.shield,
                          size: 18.sp,
                          color: scheme.outline,
                        ),
                        SizedBox(width: 8.w),
                        Text(
                          'Your data is always encrypted',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.outline,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ).animate().fadeIn(delay: 400.ms).slideY(begin: 0.1),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required String label,
    required bool enabled,
    required String hint,
    TextEditingController? controller,
    IconData? icon,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: enabled ? scheme.onSurface : scheme.outline,
          ),
        ),
        SizedBox(height: 10.h),
        TextFormField(
          enabled: enabled,
          controller: controller,
          validator: validator,
          keyboardType: keyboardType,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w600,
            color: enabled ? scheme.onSurface : scheme.outline,
          ),
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: icon != null ? Icon(icon, size: 22, color: enabled ? scheme.primary : scheme.outline) : null,
            filled: true,
            fillColor:
                enabled ? scheme.surfaceContainerHighest.withValues(alpha: 0.1) : scheme.surfaceContainerHighest.withValues(alpha: 0.4),
            contentPadding: EdgeInsets.symmetric(
              horizontal: 20.w,
              vertical: 18.h,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20.r),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20.r),
              borderSide: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20.r),
              borderSide: BorderSide(
                color: scheme.primary,
                width: 2,
              ),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20.r),
              borderSide: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.2),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
