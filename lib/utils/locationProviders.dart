import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  final locationManager = LocationManager();
  return locationManager.getCurrentLocationWithAddress();
});

final watchCurrentLocationProvider = StreamProvider<LocationData?>((ref) {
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
