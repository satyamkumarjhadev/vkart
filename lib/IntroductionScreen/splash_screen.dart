import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sure_wholesaler/core/constants/app_constants.dart';
import 'package:sure_wholesaler/core/routing/app_router.dart';
import 'package:sure_wholesaler/core/routing/app_routes.dart';
import 'package:sure_wholesaler/utils/location_base_classes/location_permissions.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );

    _opacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeIn),
    );

    _controller.forward();
    _handleStartup();
  }

  Future<void> _handleStartup() async {
    // 1. Initial animation delay
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;

    // 2. Handle Location Permissions robustly
    await _checkLocation();
    
    // 3. Navigate to next screen
    await _navigateToNext();
  }

  Future<void> _checkLocation() async {
    final status = await LocationPermissions.checkPermission();
    
    if (status == LocationPermissionResult.granted) {
      return;
    }

    if (!mounted) return;

    // Show a user-friendly dialog explaining why we need location
    final bool? proceed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.location_on_rounded, color: AppColors.brandSeed),
            SizedBox(width: 10),
            Text("Enable Location"),
          ],
        ),
        content: const Text(
          "We need your location to find the nearest stores and show available products in your area.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("NOT NOW"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("ENABLE"),
          ),
        ],
      ),
    );

    if (proceed == true) {
      final newStatus = await LocationPermissions.requestPermission();
      if (newStatus == LocationPermissionResult.deniedForever) {
        if (!mounted) return;
        await _showSettingsDialog();
      }
    }
  }

  Future<void> _showSettingsDialog() async {
    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Location Access Required"),
        content: const Text(
          "Location permission is permanently denied. Please enable it in app settings to enjoy our services.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("CANCEL"),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              LocationPermissions.openAppSettings();
            },
            child: const Text("OPEN SETTINGS"),
          ),
        ],
      ),
    );
  }

  Future<void> _navigateToNext() async {
    if (!mounted) return;

    final bool loggedIn = FirebaseAuth.instance.currentUser != null;

    if (loggedIn) {
      context.go(AppRoutes.home);
      return;
    }

    final seenOnboarding = await AppRouter.hasSeenOnboarding();
    if (!mounted) return;

    context.go(seenOnboarding ? AppRoutes.login : AppRoutes.onboarding);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.white,
      body: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white,
              theme.primaryColor.withValues(alpha: 0.05),
            ],
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // ScaleTransition(
            //   scale: _scaleAnimation,
            //   child: FadeTransition(
            //     opacity: _opacityAnimation,
            //     child: Image.asset(
            //       'assets/images/app_logo.jpeg',
            //       width: 250,
            //       height: 250,
            //     ),
            //   ),
            // ),
            const SizedBox(height: 30),
            FadeTransition(
              opacity: _opacityAnimation,
              child: Column(
                children: [
                  Text(
                    AppConfig.appName,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: theme.primaryColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    AppConfig.splashSubtitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: AppColors.grey600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 50),
            SizedBox(
              width: 40,
              child: LinearProgressIndicator(
                backgroundColor: theme.primaryColor.withValues(alpha: 0.1),
                color: theme.primaryColor,
                minHeight: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
