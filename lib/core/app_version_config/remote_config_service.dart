 
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sure_wholesaler/core/routing/app_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/asset_constants.dart';

class RemoteConfigService {
  final _remoteConfig = FirebaseRemoteConfig.instance;

  // Single key set — same app, same build, covers both user & agent

  static const String _keyLatestBuild = 'latest_build_number';
  static const String _keyMaintenanceMode = 'is_maintenance_mode';

  bool get isMaintenanceMode => _remoteConfig.getBool(_keyMaintenanceMode);

  int get latestBuildNumber {
    final intValue = _remoteConfig.getInt(_keyLatestBuild);
    if (intValue > 0) return intValue;

    final stringValue = _remoteConfig.getString(_keyLatestBuild);
    return int.tryParse(stringValue) ?? 0;
  }

  Future<void> init() async {
    await _remoteConfig.setConfigSettings(
      RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 10),
        minimumFetchInterval: Duration.zero, // 🔥 always fetch fresh
      ),
    );
    await _remoteConfig.setDefaults({
      _keyLatestBuild: 0,
      _keyMaintenanceMode: false,
    });
    await _remoteConfig.fetchAndActivate();
  }

  /// Called once on app start from App.initState — covers both user & agent.
  ///
  ///

  Future<void> checkForMaintenanceMode(BuildContext context) async {
    try {
      await init();

      final dialogContext = rootNavigatorKey.currentContext ?? context;

      if (isMaintenanceMode && dialogContext.mounted) {
        _showMaintenaceMode(dialogContext);
      }
    } catch (e) {
      debugPrint('Maintenance Check Error: $e');
    }
  }

  Future<void> checkForUpdate(BuildContext context) async {
    try {
      await init();

      final info = await PackageInfo.fromPlatform();

      final currentBuild = int.tryParse(info.buildNumber) ?? 0;

      debugPrint('Current Build: $currentBuild');

      debugPrint('Latest Build: $latestBuildNumber');

      final latestBuild = latestBuildNumber;
      final isBelowLatestVersion = currentBuild < latestBuild;

      debugPrint('Latest Build: $latestBuild');
      debugPrint('Optional Update: $isBelowLatestVersion');

      final dialogContext = rootNavigatorKey.currentContext ?? context;

      if (dialogContext.mounted && isBelowLatestVersion) {
        debugPrint('Showing update dialog');

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!dialogContext.mounted) return;
          _showUpdateDialog(dialogContext, info.packageName);
        });
      }
    } catch (e, stack) {
      debugPrint('Update Error: $e');
      debugPrintStack(stackTrace: stack);
    }
  }

  void _showUpdateDialog(BuildContext context, String packageName) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24),
          child: Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(32),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 30,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                /// Top Gradient Circle
                Container(
                  height: 92,
                  width: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        colorScheme.primary.withValues(alpha: 0.15),
                        colorScheme.primary.withValues(alpha: 0.05),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Icon(
                    Icons.system_update_alt_rounded,
                    size: 42,
                    color: colorScheme.primary,
                  ),
                ),

                const SizedBox(height: 28),

                /// Title
                Text(
                  'Update Available',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.5,
                    color: colorScheme.onSurface,
                  ),
                ),

                const SizedBox(height: 14),

                /// Subtitle
                Text(
                  'A new version is available with improvements and bug fixes. Please update for the best experience.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.6,
                  ),
                ),

                const SizedBox(height: 28),

                /// Update Button
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => _openStore(packageName),
                    style: FilledButton.styleFrom(
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: colorScheme.primary,
                      foregroundColor: colorScheme.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.download_rounded, size: 20),
                        SizedBox(width: 10),
                        Text(
                          'Update Now',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                /// Version label
                Text(
                  'New version available on Play Store',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.outline,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openStore(String packageName) async {
    final uri = Uri.parse(
      'https://play.google.com/store/apps/details?id=$packageName',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _showMaintenaceMode(BuildContext context) {
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => MaintenancePage(),
      ),
      (route) => false,
    );
  }
}

class MaintenancePage extends StatelessWidget {
  const MaintenancePage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: Stack(
        children: [
          /// Background
          Positioned(
            top: -120,
            right: -100,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.primary.withValues(alpha: 0.08),
              ),
            ),
          ),

          Positioned(
            bottom: -140,
            left: -120,
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.secondary.withValues(alpha: 0.06),
              ),
            ),
          ),

          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 20,
                ),
                child: Column(
                  children: [
                    /// IMAGE + FLOATING LOGO
                    Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          height: 260,
                          width: 260,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(30),
                          ),
                          child: Image.asset(
                            AssetConstants.maintenaceImg,
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer
                                      .withValues(alpha: 0.20),
                                  borderRadius: BorderRadius.circular(30),
                                ),
                                child: Center(
                                  child: Icon(
                                    Icons.construction_rounded,
                                    size: 56,
                                    color: scheme.primary,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),

                        /// Floating Circular Logo
                        Positioned(
                          bottom: -30,
                          child: Container(
                            height: 100,
                            width: 100,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: scheme.surface,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.12),
                                  blurRadius: 15,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: Image.asset(
                                AssetConstants.appLogoCleanBg,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 60),

                    Text(
                      'Under Maintenance',
                      textAlign: TextAlign.center,
                      style:
                          Theme.of(context).textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                    ),

                    const SizedBox(height: 16),

                    Text(
                      'We are currently upgrading our services to provide you with a better experience.\n\nPlease check back again shortly.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.6,
                          ),
                    ),

                    const SizedBox(height: 32),

                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.schedule,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            "We'll be back soon",
                            style: TextStyle(
                              color: scheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
