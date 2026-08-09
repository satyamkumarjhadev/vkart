
import 'dart:async';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sure_wholesaler/core/constants/app_constants.dart';
import 'package:sure_wholesaler/core/routing/app_router.dart';
import 'package:sure_wholesaler/core/services/inapp_messaging_service.dart';
import 'package:sure_wholesaler/core/services/notification_service.dart';
import 'package:sure_wholesaler/core/theme/app_theme.dart';
import 'package:sure_wholesaler/firebase_options.dart';

@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  await AwesomeNotifications().createNotification(
    content: NotificationContent(
      id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      channelKey: NotificationChannels.fcm,
      title: message.notification?.title ?? 'New Notification',
      body: message.notification?.body ?? '',
      icon: AppConfig.launcherIconResource,
      notificationLayout: NotificationLayout.Default,
      payload: message.data.map((k, v) => MapEntry(k, v.toString())),
    ),
  );
}

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    print("--- MAIN STARTED ---");
    await _bootstrap();
  }, (error, stack) {
    debugPrint('═══ Uncaught error ═══\n$error\n$stack');
  });
}

Future<void> _bootstrap() async {
  print("--- BOOTSTRAP STARTED ---");
  try {
    if (Firebase.apps.isEmpty) {
      print("--- INITIALIZING FIREBASE ---");
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    print("--- FIREBASE INITIALIZED ---");

    if (kDebugMode) {
      await FirebaseAppCheck.instance.activate(
        androidProvider: AndroidProvider.debug,
      );
    } else {
      await FirebaseAppCheck.instance.activate(
        androidProvider: AndroidProvider.playIntegrity,
      );
    }
  } catch (e) {
    debugPrint("--- FIREBASE INIT ERROR: $e ---");
  }

  // Notifications — channels only; permission is requested after runApp
  try {
    await AwesomeNotifications().initialize(
      AppConfig.launcherIconResource,
      [
        NotificationChannel(
          channelKey: NotificationChannels.basic,
          channelName: NotificationChannels.basicName,
          channelDescription: NotificationChannels.basicDescription,
          importance: NotificationImportance.High,
          channelShowBadge: true,
        ),
        NotificationChannel(
          channelKey: NotificationChannels.scheduled,
          channelName: NotificationChannels.scheduledName,
          channelDescription: NotificationChannels.scheduledDescription,
          importance: NotificationImportance.High,
          channelShowBadge: true,
        ),
        NotificationChannel(
          channelKey: NotificationChannels.fcm,
          channelName: NotificationChannels.fcmName,
          channelDescription: NotificationChannels.fcmDescription,
          importance: NotificationImportance.Max,
          playSound: true,
          enableVibration: true,
          channelShowBadge: true,
        ),
      ],
      debug: kDebugMode,
    );
  } catch (e) {
    debugPrint("AwesomeNotifications init error: $e");
  }

  try {
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
    await NotificationService.init();
  } catch (e) {
    debugPrint("NotificationService init error: $e");
  }

  try {
    await InAppMessagingService.init();
  } catch (e) {
    debugPrint("InAppMessaging init error: $e");
  }

  runApp(SafeArea(
      top: false,
      child: const ProviderScope(
        child: MyApp(),
      )));
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();

    // Request notification permission now that the UI context exists
    AwesomeNotifications().isNotificationAllowed().then((isAllowed) {
      if (!isAllowed) {
        AwesomeNotifications().requestPermissionToSendNotifications();
      }
    });

    // Set up AwesomeNotifications tap listener (foreground + background)
    NotificationService.setupActionListeners();

    // Listen for background-to-foreground notification taps via FCM
    NotificationService.setupBackgroundTapListener();

    // 1. Initial check after startup
    Future.delayed(const Duration(seconds: 2), () {
      NotificationService.handleTerminatedState();
      _checkLocationAndPermissions();
    });

    // 2. Real-time location service listener
    Geolocator.getServiceStatusStream().listen((ServiceStatus status) {
      if (status == ServiceStatus.disabled) {
        _showLocationServiceDialog();
      } else if (status == ServiceStatus.enabled) {
        if (_isDialogShowing && mounted) {
          Navigator.of(rootNavigatorKey.currentContext!).pop();
          _isDialogShowing = false;
        }
      }
    });
  }

  bool _isDialogShowing = false;

  Future<void> _checkLocationAndPermissions() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _showLocationServiceDialog();
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
  }

  void _showLocationServiceDialog() {
    if (_isDialogShowing) return;

    final context = rootNavigatorKey.currentContext;
    if (context == null) return;

    _isDialogShowing = true;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20.r)),
        title: Row(
          children: [
            Icon(Icons.location_off_rounded, color: Colors.redAccent, size: 28.sp),
            SizedBox(width: 10.w),
            const Text('Location is Off'),
          ],
        ),
        content: const Text(
          'Your location is off. Please enable it for better service and accurate delivery tracking.',
        ),
        actions: [
          ElevatedButton(
            onPressed: () async {
              await Geolocator.openLocationSettings();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.brandSeed,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
            ),
            child: const Text('ENABLE NOW'),
          ),
        ],
      ),
    ).then((_) => _isDialogShowing = false);
  }

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: AppDimensions.designSize,
      minTextAdapt: true,
      splitScreenMode: true,
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        title: AppConfig.appName,
        theme: AppTheme.lightTheme,
        themeMode: ThemeMode.system,
        routerConfig: AppRouter.router,
      ),
    );
  }
}
