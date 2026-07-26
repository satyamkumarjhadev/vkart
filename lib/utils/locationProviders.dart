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
  // Listen for service status changes and invalidate this provider to restart stream
  ref.listen(locationServiceProvider, (previous, next) {
    if (next.value == ServiceStatus.enabled) {
      ref.invalidateSelf();
    }
  });
  
  final locationManager = LocationManager();
  return locationManager.getCurrentLocationWithAddress();
});


final watchCurrentLocationProvider = StreamProvider<LocationData?>((ref) {
  // Listen for service status changes and invalidate this provider to restart stream
  ref.listen(locationServiceProvider, (previous, next) {
    if (next.value == ServiceStatus.enabled) {
      ref.invalidateSelf();
    }
  });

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

final locationServiceProvider = StreamProvider<ServiceStatus>((ref) {
  return Geolocator.getServiceStatusStream();
});

final locationPermissionProvider = FutureProvider<LocationPermission>((ref) async {
  return await Geolocator.checkPermission();
});

