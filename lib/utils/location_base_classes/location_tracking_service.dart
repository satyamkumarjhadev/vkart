import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'location_permissions.dart';
import 'location_service.dart' as location_service;

/// Result returned by [LocationTrackingService.startTracking].
enum LocationStartResult {
  started,
  alreadyRunning,
  permissionDenied,
  permissionPermanentlyDenied,
  gpsDisabled,
  notLoggedIn,
}

/// Configuration for location tracking
class LocationTrackingConfig {
  final LocationAccuracy accuracy;
  final int distanceFilter;
  final Duration updateInterval;
  final bool enableBackgroundTracking;
  final bool saveToFirebase;
  final String? userId;

  const LocationTrackingConfig({
    this.accuracy = LocationAccuracy.high,
    this.distanceFilter = 10,
    this.updateInterval = const Duration(seconds: 30),
    this.enableBackgroundTracking = true,
    this.saveToFirebase = true,
    this.userId,
  });
}

/// Enhanced service for handling GPS permission checking and location tracking.
/// Supports both foreground and background tracking with Firebase integration.
class LocationTrackingService {
  static final LocationTrackingService _instance =
      LocationTrackingService._internal();
  factory LocationTrackingService() => _instance;
  LocationTrackingService._internal();

  final location_service.LocationService _locationService =
      location_service.LocationService();
  bool _isTracking = false;
  StreamSubscription<Position>? _positionSubscription;
  Timer? _firebaseUpdateTimer;
  String? _currentUserId;
  Position? _lastPosition;
  final StreamController<bool> _trackingStateController =
      StreamController<bool>.broadcast();
  final StreamController<Position> _positionController =
      StreamController<Position>.broadcast();
  final StreamController<LocationStartResult> _statusController =
      StreamController<LocationStartResult>.broadcast();

  /// Whether location tracking is currently active
  bool get isTracking => _isTracking;

  /// Emits `true` when tracking starts and `false` when it stops.
  Stream<bool> get trackingStateStream => _trackingStateController.stream;

  /// Emits the latest tracked device position in real time.
  Stream<Position> get positionStream => _positionController.stream;

  /// Emits tracking lifecycle results such as permission failures or start success.
  Stream<LocationStartResult> get trackingStatusStream =>
      _statusController.stream;

  /// Check and request permission. Returns the result so the caller can show UI.
  Future<LocationStartResult> checkPermission() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return LocationStartResult.notLoggedIn;

    final permissionResult = await LocationPermissions.checkPermission();

    switch (permissionResult) {
      case LocationPermissionResult.granted:
        return LocationStartResult.started;
      case LocationPermissionResult.denied:
        return LocationStartResult.permissionDenied;
      case LocationPermissionResult.deniedForever:
        return LocationStartResult.permissionPermanentlyDenied;
      case LocationPermissionResult.servicesDisabled:
        return LocationStartResult.gpsDisabled;
    }
  }

  /// Legacy alias kept for backward compatibility
  Future<LocationStartResult> startTracking() async {
    return startTrackingWithConfig(const LocationTrackingConfig());
  }

  /// Stream wrapper for callers that want to react to the start result.
  Stream<LocationStartResult> startTrackingStream({
    LocationTrackingConfig config = const LocationTrackingConfig(),
  }) async* {
    yield await startTrackingWithConfig(config);
  }

  /// Start location tracking with custom configuration
  Future<LocationStartResult> startTrackingWithConfig(
      LocationTrackingConfig config) async {
    final user =
        FirebaseAuth.instance.currentUser ?? FirebaseAuth.instance.currentUser;
    if (user == null) {
      _statusController.add(LocationStartResult.notLoggedIn);
      return LocationStartResult.notLoggedIn;
    }

    if (_isTracking) {
      _statusController.add(LocationStartResult.alreadyRunning);
      return LocationStartResult.alreadyRunning;
    }

    _currentUserId = config.userId ?? user.uid;

    // Check permissions
    final permissionResult = await checkPermission();
    if (permissionResult != LocationStartResult.started) {
      _statusController.add(permissionResult);
      return permissionResult;
    }

    _isTracking = true;
    _trackingStateController.add(true);

    // Start foreground/background tracking if enabled
    if (config.enableBackgroundTracking) {
      await _startForegroundService();
    }

    // Start the shared position stream so tracking delegates raw GPS work.
    _positionSubscription = _locationService
        .watchCurrentPosition(
          settings: location_service.LocationRequestSettings(
            accuracy: config.accuracy,
            distanceFilter: config.distanceFilter,
          ),
        )
        .where((position) => position != null)
        .cast<Position>()
        .listen(
      (Position position) => _handlePositionUpdate(position, config),
      onError: (error) {
        print('Location tracking error: $error');
        _stopTrackingInternal();
      },
    );

    // Start periodic Firebase updates if enabled
    if (config.saveToFirebase) {
      _startFirebaseUpdates(config.updateInterval);
    }

    _statusController.add(LocationStartResult.started);
    return LocationStartResult.started;
  }

  /// Stop location tracking
  Future<void> stopTracking() async {
    await _stopTrackingInternal();
  }

  /// Stream wrapper for callers that want to await stop completion reactively.
  Stream<void> stopTrackingStream() async* {
    await stopTracking();
  }

  Future<void> _stopTrackingInternal() async {
    await _positionSubscription?.cancel();
    _positionSubscription = null;

    _firebaseUpdateTimer?.cancel();
    _firebaseUpdateTimer = null;

    _isTracking = false;
    _trackingStateController.add(false);

    // Stop foreground service
    await _stopForegroundService();

    // Update Firebase to mark tracking as stopped
    if (_currentUserId != null) {
      try {
        await FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'vkart-store')
            .collection('boyInfo')
            .doc(_currentUserId)
            .set({
          'isOnDelivery': false,
          'lastLocationUpdate': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (e) {
        print('Error updating tracking status: $e');
      }
    }

    _lastPosition = null;
    _currentUserId = null;
  }

  void _handlePositionUpdate(Position position, LocationTrackingConfig config) {
    if (!isTracking || _currentUserId == null) return;

    _lastPosition = position;
    _positionController.add(position);
    print('Location update: ${position.latitude}, ${position.longitude}');

    // Save to Firebase immediately if configured
    if (config.saveToFirebase) {
      _saveLocationToFirebase(position);
    }
  }

  Future<void> _saveLocationToFirebase(Position position) async {
    if (_currentUserId == null) return;

    try {
      final locationData = {
        'latitude': position.latitude,
        'longitude': position.longitude,
        'accuracy': position.accuracy,
        'altitude': position.altitude,
        'speed': position.speed,
        'heading': position.heading,
        'timestamp': FieldValue.serverTimestamp(),
        'lastUpdated': DateTime.now().toIso8601String(),
        'currentLocation': {
          'latitude': position.latitude,
          'longitude': position.longitude,
          'speed': position.speed,
          'accuracy': position.accuracy,
          'altitude': position.altitude,
          'heading': position.heading,
        },
        'lastLocationUpdate': FieldValue.serverTimestamp(),
        'isLocationSharingEnabled': true,
      };

      await FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'vkart-store')
          .collection('boyInfo')
          .doc(_currentUserId)
          .set(locationData, SetOptions(merge: true));

      print("Location saved to Firebase for user: $_currentUserId");
    } catch (e) {
      print("Error saving location to Firebase: $e");
    }
  }

  void _startFirebaseUpdates(Duration interval) {
    _firebaseUpdateTimer?.cancel();
    _firebaseUpdateTimer = Timer.periodic(interval, (_) async {
      if (!isTracking) return;

      final position =
          _lastPosition ?? await _locationService.getLastKnownPosition();
      if (position != null) {
        await _saveLocationToFirebase(position);
      }
    });
  }

  Future<void> _startForegroundService() async {
    if (!Platform.isAndroid) return;

    try {
      await FlutterForegroundTask.startService(
        notificationTitle: 'Location Tracking',
        notificationText: 'Tracking your location for delivery updates',
        callback: _foregroundTaskCallback,
      );
    } catch (e) {
      print('Error starting foreground service: $e');
    }
  }

  Future<void> _stopForegroundService() async {
    if (!Platform.isAndroid) return;

    try {
      await FlutterForegroundTask.stopService();
    } catch (e) {
      print('Error stopping foreground service: $e');
    }
  }

  @pragma('vm:entry-point')
  static void _foregroundTaskCallback() {
    FlutterForegroundTask.setTaskHandler(_LocationTaskHandler());
  }
}

/// Foreground task handler for background location tracking
class _LocationTaskHandler extends TaskHandler {
  StreamSubscription<Position>? _sub;
  String? _uid;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    try {
      _uid = FirebaseAuth.instance.currentUser?.uid;
      if (_uid == null) return;

      _startStream();
    } catch (e) {
      print('Error in foreground task start: $e');
    }
  }

  void _startStream() {
    _sub?.cancel();
    _sub = location_service.LocationService()
        .startPositionStream(
      settings: const location_service.LocationRequestSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 15,
      ),
    )
        .listen(
      _write,
      onError: (_) {
        _sub?.cancel();
        Future.delayed(const Duration(seconds: 5), _startStream);
      },
    );
  }

  Future<void> _write(Position p) async {
    if (_uid == null) return;

    try {
      await FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'vkart-store').collection('boyInfo').doc(_uid).set({
        'latitude': p.latitude,
        'longitude': p.longitude,
        'location': {
          'latitude': p.latitude,
          'longitude': p.longitude,
          'speed': p.speed
        },
        'currentLocation': {
          'latitude': p.latitude,
          'longitude': p.longitude,
          'speed': p.speed,
          'accuracy': p.accuracy,
        },
        'lastLocationUpdate': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      print('Error writing location in foreground task: $e');
    }
  }

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _sub?.cancel();
    _sub = null;
  }
}
