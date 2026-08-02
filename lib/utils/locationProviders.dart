import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:sure_wholesaler/utils/location_base_classes/geocoding_service.dart';
import 'package:sure_wholesaler/utils/location_base_classes/location_manager.dart';
import 'package:sure_wholesaler/utils/location_base_classes/location_models.dart';
import 'package:tuple/tuple.dart';

final locationInitlializerProvider = FutureProvider<void>((ref) async {
  final locationManager = LocationManager();
  await locationManager.initialize().first;
});

final currentLocationProvider = StreamProvider<LocationData?>((ref) {
  // 1. Re-run this provider whenever permission status changes
  final permission = ref.watch(locationPermissionProvider).value;
  
  // 2. Re-run whenever service status changes (GPS On/Off)
  final serviceStatus = ref.watch(locationServiceProvider).value;

  if (permission == LocationPermission.denied || 
      permission == LocationPermission.deniedForever ||
      serviceStatus == ServiceStatus.disabled) {
    return Stream.value(null);
  }
  
  final locationManager = LocationManager();
  return locationManager.getCurrentLocationWithAddress();
});

final watchCurrentLocationProvider = StreamProvider<LocationData?>((ref) {
  // Re-run whenever permission changes
  ref.watch(locationPermissionProvider);
  
  final locationManager = LocationManager();
  return locationManager.watchCurrentLocationWithAddress();
});

// straight-line distance between coordinates (Haversine)
final roadDistanceBetweenCoordinatesProvider =
    StreamProvider.family<double?, Tuple2<LatLng, LatLng>>((ref, coordinates) {
  final locationManager = LocationManager();
  return locationManager.geocoding
      .watchDistanceBetweenCoordinates(coordinates.item1, coordinates.item2);
});

final locationServiceProvider = StreamProvider<ServiceStatus>((ref) async* {
  // Emit initial status immediately
  final initial = await Geolocator.isLocationServiceEnabled();
  yield initial ? ServiceStatus.enabled : ServiceStatus.disabled;

  // Then yield from the real-time stream
  yield* Geolocator.getServiceStatusStream();
});

final locationPermissionProvider = StreamProvider<LocationPermission>((ref) {
  // Poll every 1 second for faster reaction to permission changes
  return Stream.periodic(const Duration(seconds: 1))
      .asyncMap((_) => Geolocator.checkPermission())
      .distinct();
});
