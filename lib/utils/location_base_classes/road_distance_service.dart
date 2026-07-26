import 'dart:convert';

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:sure_wholesaler/core/constants/app_credentials.dart';
import 'package:sure_wholesaler/utils/location_base_classes/geocoding_service.dart';

class RoadDistanceService {
  static String get _googleApiKey =>
      AppCredentials.googleWebServiceApiKey.isNotEmpty ? AppCredentials.googleWebServiceApiKey : AppCredentials.googleMapApiKey;

  /// Calculate distance between coordinates in meters
  static Future<double?> distanceBetweenCoordinates(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) async {
    try {
      final origin = "${lat1.toStringAsFixed(14)},${lng1.toStringAsFixed(14)}";
      final dest = "${lat2.toStringAsFixed(14)},${lng2.toStringAsFixed(14)}";

      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/distancematrix/json'
        '?origins=$origin'
        '&destinations=$dest'
        '&mode=driving'
        '&key=$_googleApiKey',
      );

      final response = await http.get(url).timeout(
            const Duration(seconds: 10),
            onTimeout: () => throw Exception('Distance Matrix timeout - Check internet connection'),
          );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'OK') {
          final element = data['rows'][0]['elements'][0];
          if (element['status'] == 'OK') {
            return (element['distance']['value'] as num).toDouble(); // meters
          } else {
            print('[RoadDistanceService] Distance Matrix Element Error: ${element['status']}');
          }
        } else {
          print('[RoadDistanceService] Distance Matrix API Error: ${data['status']} - ${data['error_message'] ?? ''}');
        }
      }
      return null;
    } catch (e) {
      print('[RoadDistanceService] distanceBetweenCoordinates Exception: $e');
      return null;
    }
  }

  /// Convert address to coordinates using Google Maps API
  static Future<GeocodingResult> addressToCoordinates(String address) async {
    try {
      if (address.trim().isEmpty) {
        return GeocodingResult.failure('Address cannot be empty');
      }

      final encodedAddress = Uri.encodeComponent(address.trim());
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/geocode/json?address=$encodedAddress&key=$_googleApiKey',
      );

      final response = await http.get(url).timeout(
            const Duration(seconds: 10),
            onTimeout: () => throw Exception('Geocoding timeout - Please check your internet connection'),
          );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        if (data['status'] == 'OK' && data['results'].isNotEmpty) {
          final location = data['results'][0]['geometry']['location'];
          final latLng = LatLng(
            location['lat'].toDouble(),
            location['lng'].toDouble(),
          );
          final formattedAddress = data['results'][0]['formatted_address'] as String;

          return GeocodingResult.success(latLng, formattedAddress);
        } else if (data['status'] == 'ZERO_RESULTS') {
          return GeocodingResult.failure('Location not found: $address');
        } else if (data['status'] == 'REQUEST_DENIED') {
          return GeocodingResult.failure('API Key error - Please check your Google Maps API key and enable Geocoding API');
        } else if (data['status'] == 'OVER_QUERY_LIMIT') {
          return GeocodingResult.failure('API quota exceeded - Please try again later');
        } else {
          return GeocodingResult.failure('Geocoding failed: ${data['status']}');
        }
      } else {
        return GeocodingResult.failure('Server error: ${response.statusCode}');
      }
    } catch (e) {
      return GeocodingResult.failure('Geocoding error: $e');
    }
  }
}
