import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:sure_wholesaler/core/constants/app_constants.dart';
import 'package:sure_wholesaler/core/constants/asset_constants.dart';
import 'package:sure_wholesaler/core/routing/app_routes.dart';
import 'package:sure_wholesaler/utils/location_base_classes/location_permissions.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _mobileController = TextEditingController();
  final _focusNode = FocusNode();

  bool _isLoading = false;
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _focusNode
        .addListener(() => setState(() => _isFocused = _focusNode.hasFocus));
    
    // Check location permission when user reaches login screen
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkLocationRequirement();
    });
  }

  Future<void> _checkLocationRequirement() async {
    final status = await LocationPermissions.checkPermission();
    if (status != LocationPermissionResult.granted) {
      if (!mounted) return;
      
      // Optionally show a small snackbar or non-blocking prompt
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text("Enable location to see products in your area"),
          action: SnackBarAction(
            label: "ENABLE",
            onPressed: () => _requestLocation(),
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  Future<void> _requestLocation() async {
    final status = await LocationPermissions.requestPermission();
    if (status == LocationPermissionResult.deniedForever) {
      if (!mounted) return;
      _showLocationSettingsDialog();
    }
  }

  void _showLocationSettingsDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Location Access"),
        content: const Text("Please enable location in settings to find nearby stores."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("CANCEL")),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              LocationPermissions.openAppSettings();
            },
            child: const Text("SETTINGS"),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _mobileController.dispose();
    _focusNode.dispose();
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
          Positioned(
            bottom: -50.h,
            left: -50.w,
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
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 24.w),
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      // Logo/Illustration Area
                      // Container(
                      //   padding: EdgeInsets.all(20.w),
                      //   decoration: BoxDecoration(
                      //     shape: BoxShape.circle,
                      //     color: scheme.primaryContainer.withValues(alpha: 0.2),
                      //   ),
                      //   child: Image.asset(
                      //     AssetConstants.illuOnlineOrdering,
                      //     height: 140.h,
                      //     fit: BoxFit.contain,
                      //   ),
                      // ).animate().fadeIn(duration: 600.ms).scale(curve: Curves.easeOutBack),
                      //
                      SizedBox(height: 32.h),

                      // Welcome Text
                      Column(
                        children: [
                          Text(
                            AppConfig.appName,
                            style: theme.textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: scheme.primary,
                              letterSpacing: -1,
                            ),
                          ),
                          SizedBox(height: 8.h),
                          Text(
                            AppConfig.tagline,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ).animate().fadeIn(delay: 300.ms).slideY(begin: 0.2),

                      SizedBox(height: 48.h),

                      // Input Card
                      Form(
                        key: _formKey,
                        child: Container(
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
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Login",
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SizedBox(height: 8.h),
                              Text(
                                "Enter your mobile number to get started",
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              SizedBox(height: 32.h),
                              
                              _buildPhoneInput(scheme, theme),
                              
                              SizedBox(height: 32.h),
                              
                              _buildSubmitButton(scheme),
                            ],
                          ),
                        ),
                      ).animate().fadeIn(delay: 450.ms).slideY(begin: 0.1),

                      SizedBox(height: 40.h),

                      // Footer Links
                      _buildFooterLinks(scheme),
                      
                      SizedBox(height: 20.h),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhoneInput(ColorScheme scheme, ThemeData theme) {
    return AnimatedContainer(
      duration: 300.ms,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20.r),
        boxShadow: _isFocused
            ? [
                BoxShadow(
                  color: scheme.primary.withValues(alpha: 0.1),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : [],
      ),
      child: TextFormField(
        controller: _mobileController,
        focusNode: _focusNode,
        keyboardType: TextInputType.phone,
        maxLength: 10,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
          letterSpacing: 1.5,
        ),
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          _FirstDigitAllowedFormatter(),
        ],
        decoration: _buildInputDecoration(scheme, theme),
        validator: (value) => (value?.length != 10)
            ? 'Enter a valid 10-digit number'
            : null,
      ),
    );
  }

  InputDecoration _buildInputDecoration(ColorScheme scheme, ThemeData theme) {
    return InputDecoration(
      hintText: 'Mobile Number',
      counterText: '',
      prefixIcon: Container(
        padding: EdgeInsets.symmetric(horizontal: 16.w),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              AppConfig.phonePrefix,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
                color: scheme.primary,
              ),
            ),
            SizedBox(width: 12.w),
            Container(width: 1.5, height: 24, color: scheme.outlineVariant),
          ],
        ),
      ),
      filled: true,
      fillColor: _isFocused
          ? scheme.surface
          : scheme.surfaceContainerHighest.withValues(alpha: 0.2),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20.r),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20.r),
        borderSide: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20.r),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      contentPadding: EdgeInsets.symmetric(vertical: 18.h, horizontal: 20.w),
    );
  }

  Widget _buildSubmitButton(ColorScheme scheme) {
    return SizedBox(
      width: double.infinity,
      height: 60.h,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20.r),
          ),
          elevation: 0,
        ),
        onPressed: _isLoading ? null : _handleLogin,
        child: _isLoading
            ? SizedBox(
                height: 24.w,
                width: 24.w,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: scheme.onPrimary,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Text(
                    'Get OTP',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                  SizedBox(width: 8),
                  Icon(Icons.arrow_forward_rounded, size: 20),
                ],
              ),
      ),
    ).animate(target: _isLoading ? 0 : 1).shimmer(
          duration: 2.seconds,
          color: scheme.onPrimary.withValues(alpha: 0.2),
        );
  }

  Widget _buildFooterLinks(ColorScheme scheme) {
    return Wrap(
      spacing: 8.w,
      alignment: WrapAlignment.center,
      children: [
        _footerAction(Icons.help_outline, "Help", scheme, 
          () => context.push(AppRoutes.helpSupport)),
        _footerAction(Icons.description_outlined, "Privacy", scheme, 
          () => context.push(AppRoutes.privacyPolicy)),
        _footerAction(Icons.privacy_tip_outlined, "Terms", scheme, 
          () => context.push(AppRoutes.privacyPolicy)),
      ],
    ).animate().fadeIn(delay: 1.seconds);
  }

  Widget _footerAction(IconData icon, String label, ColorScheme scheme, VoidCallback onTap) {
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18, color: scheme.primary.withValues(alpha: 0.6)),
      label: Text(
        label,
        style: TextStyle(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600),
      ),
    );
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) {
      HapticFeedback.vibrate();
      return;
    }
    HapticFeedback.lightImpact();
    _sendOTP();
  }

  Future<void> _sendOTP() async {
    setState(() => _isLoading = true);

    final mobile = _mobileController.text.trim();

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: '${AppConfig.phonePrefix}$mobile',
        verificationCompleted: (_) {
          setState(() => _isLoading = false);
        },
        verificationFailed: (e) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.message ?? 'Verification failed')),
          );
        },
        codeSent: (verificationId, _) {
          setState(() => _isLoading = false);
          context.pushReplacement(
            AppRoutes.otpVerification,
            extra: {
              'mobileNumber': mobile,
              'verificationId': verificationId,
            },
          );
        },
        codeAutoRetrievalTimeout: (_) {
          if(mounted) setState(() => _isLoading = false);
        },
      );
    } catch (e) {
      if(mounted) setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }
}

class _FirstDigitAllowedFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.isEmpty) return newValue;
    return RegExp(r'^[06789]').hasMatch(text) ? newValue : oldValue;
  }
}
