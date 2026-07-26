import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:sure_wholesaler/core/constants/app_constants.dart';
import 'package:sure_wholesaler/core/routing/app_routes.dart';

import 'package:sure_wholesaler/utils/location_base_classes/location_service.dart';
import 'package:sure_wholesaler/models/address_model.dart';
import 'package:sure_wholesaler/notifiers/address_notifier.dart';
import 'package:sure_wholesaler/widgets/select_address_on_map.dart';
import 'package:sure_wholesaler/widgets/app_loader.dart';

class AddNewAddressBottomSheet extends ConsumerStatefulWidget {
  const AddNewAddressBottomSheet({super.key});

  @override
  ConsumerState<AddNewAddressBottomSheet> createState() =>
      _AddNewAddressBottomSheetState();
}

class _AddNewAddressBottomSheetState
    extends ConsumerState<AddNewAddressBottomSheet> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final _pinCodeController = TextEditingController();
  final _cityController = TextEditingController();
  final _phoneController = TextEditingController();
  final _stateController = TextEditingController();

  String? _selectedState;
  List<String> _states = [];
  bool _isLoadingStates = false;
  bool _isSaving = false;
  bool _isFetchingLocation = false;
  String _errorMessage = '';

  bool _isFromCurrentLocation = false;
  double? _latitude;
  double? _longitude;

  @override
  void initState() {
    super.initState();
    // _fetchStates();
  }

  void _onPickLocation() async {
    final picked = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SelectAddressOnMapScreen(
          initialLatitude: _latitude,
          initialLongitude: _longitude,
        ),
      ),
    );

    if (picked == null || !mounted) return;

    final placemark = picked['placemark'] as geocoding.Placemark?;
    setState(() {
      _latitude = picked['latitude'] as double?;
      _longitude = picked['longitude'] as double?;
      _isFromCurrentLocation = true; // Treating map pick as verified location
      if (picked['address'] != null) {
        _addressController.text = picked['address'];
      }
    });

    if (placemark != null) {
      _fillAddressFieldsFromPlacemark(placemark);
    }
  }

  Future<void> _fetchStates() async {
    setState(() {
      _isLoadingStates = true;
      _errorMessage = '';
    });

    try {
      final response = await http.get(
        Uri.parse(AppEndpoints.locationApi),
      );

      final data = json.decode(response.body);
      final statesData = data['data']?['states'] as List?;

      if (statesData == null) throw Exception();

      _states = statesData.map((e) => e['name'].toString()).toList();
    } catch (_) {
      _states = const [
        'Bihar',
        'Delhi',
        'Maharashtra',
        'Karnataka',
        'Tamil Nadu',
        'Uttar Pradesh',
        'West Bengal',
      ];
      _errorMessage = 'Failed to load states. Using defaults.';
    } finally {
      setState(() => _isLoadingStates = false);
    }
  }

  Future<void> _fetchCurrentLocation() async {
    if (_isFetchingLocation) return;

    setState(() => _isFetchingLocation = true);

    try {
      final location = await LocationService.getCurrentLocation();
      final placemark = await LocationService.getFullAddress(
        location.latitude!,
        location.longitude!,
      );

      _fillAddressFieldsFromPlacemark(placemark);

      if (_states.isNotEmpty) {
        _selectedState = _states.firstWhere(
          (s) => s.toLowerCase() == placemark.administrativeArea?.toLowerCase(),
          orElse: () => _selectedState ?? '',
        );
      }

      _latitude = location.latitude;
      _longitude = location.longitude;
      _isFromCurrentLocation = true;

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Location fetched successfully'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to fetch location'),
          ),
        );
      }
    } finally {
      setState(() => _isFetchingLocation = false);
    }
  }

  void _fillAddressFieldsFromPlacemark(geocoding.Placemark placemark) {
    _addressController.text = [
      placemark.street,
      placemark.subLocality,
      placemark.locality
    ].where((e) => e != null && e.isNotEmpty).join(', ');

    _cityController.text =
        placemark.locality ?? placemark.subAdministrativeArea ?? '';
    _pinCodeController.text = placemark.postalCode ?? '';
    _stateController.text = placemark.administrativeArea ?? '';
  }

  Future<void> _saveAddress() async {
    setState(() => _errorMessage = '');

    if (!_isFromCurrentLocation) {
      setState(() {
        _errorMessage =
            'Please use "Current Location" for accurate location details.';
      });
      return;
    }

    if (!_formKey.currentState!.validate()) {
      setState(() {
        _errorMessage = 'Please fill all required fields';
      });
      return;
    }

    setState(() => _isSaving = true);

    try {
      final address = UserAddressModel(
        userId: FirebaseAuth.instance.currentUser?.uid ?? '',
        name: _nameController.text.trim(),
        address: _addressController.text.trim(),
        pinCode: _pinCodeController.text.trim(),
        city: _cityController.text.trim(),
        state: _stateController.text.trim(),
        phone: _phoneController.text.trim(),
        isDefault: false,
        latitude: _latitude!,
        longitude: _longitude!,
      );

      await ref.read(addressProvider.notifier).saveAddress(address);

      if (mounted) Navigator.pop(context);
    } finally {
      setState(() => _isSaving = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _pinCodeController.dispose();
    _cityController.dispose();
    _phoneController.dispose();
    _stateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: EdgeInsets.fromLTRB(
        16.w,
        16.h,
        16.w,
        MediaQuery.of(context).viewInsets.bottom + 16.h,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              /// Drag handle
              Center(
                child: Container(
                  width: 40.w,
                  height: 5.h,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2.r),
                  ),
                ),
              ),
              SizedBox(height: 16.h),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Add a new address',
                    style: theme.textTheme.titleLarge,
                  ),
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.map_outlined),
                        onPressed: _onPickLocation,
                        tooltip: 'Pick on Map',
                        color: theme.colorScheme.primary,
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ],
              ),

              SizedBox(height: 8.h),

              /// Use current location
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  FilledButton.tonalIcon(
                    onPressed:
                        _isFetchingLocation ? null : _fetchCurrentLocation,
                    icon: _isFetchingLocation
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: AppLoader(
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.my_location),
                    label: Text(
                      _isFetchingLocation
                          ? 'Fetching location...'
                          : 'Use current location',
                    ),
                  ),

// buildCordinates Widget

                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: Container(
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(25.r),
                          border: Border.all(
                            color: theme.colorScheme.primary.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              if (_latitude != null &&
                                  _longitude != null &&
                                  _isFromCurrentLocation) ...[
                                Padding(
                                  padding: const EdgeInsets.all(3.0),
                                  child: Text(
                                    "Lat: ${_latitude!}",
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(3.0),
                                  child: Text(
                                    "Long: ${_longitude!}",
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ] else ...[
                                Padding(
                                  padding: const EdgeInsets.all(3.0),
                                  child: Text(
                                    "Lat: N/A",
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(3.0),
                                  child: Text(
                                    "Long: N/A",
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                ],
              ),
// always use  current location
              Padding(
                padding: EdgeInsets.only(top: 8.h),
                child: Text(
                  '* Always use "Current Location" to ensure accurate delivery coordinates.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.error,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),

              _SectionField(
                label: 'Name *',
                controller: _nameController,
                validator: (v) => v!.isEmpty ? 'Required' : null,
              ),
              _SectionField(
                label: 'Address *',
                controller: _addressController,
                maxLines: 3,
                validator: (v) => v!.isEmpty ? 'Required' : null,
              ),
              _SectionField(
                label: 'PIN Code *',
                controller: _pinCodeController,
                keyboardType: TextInputType.number,
                validator: (v) => v!.length != 6 ? 'Invalid' : null,
              ),
              _SectionField(
                label: 'State *',
                controller: _stateController,
                keyboardType: TextInputType.text,
                validator: (v) => v!.isEmpty ? 'Invalid' : null,
              ),

              _SectionField(
                label: 'City',
                controller: _cityController,
              ),
              _SectionField(
                label: 'Phone *',
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                validator: (v) => v!.length != 10 ? 'Invalid' : null,
              ),

              if (_errorMessage.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(top: 8.h),
                  child: Text(
                    _errorMessage,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.error),
                  ),
                ),

              SizedBox(height: 24.h),

              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _isSaving ? null : _saveAddress,
                  child: _isSaving
                      ? LoadingAnimationWidget.staggeredDotsWave(
                          color: theme.colorScheme.onPrimary,
                          size: 30.sp,
                        )
                      : const Text('Save Address'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ---------------- SHARED FIELD ----------------
class _SectionField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final TextInputType keyboardType;
  final int maxLines;
  final String? Function(String?)? validator;

  const _SectionField({
    required this.label,
    required this.controller,
    this.keyboardType = TextInputType.text,
    this.maxLines = 1,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.only(top: 16.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.titleMedium),
          SizedBox(height: 8.h),
          TextFormField(
            controller: controller,
            keyboardType: keyboardType,
            maxLines: maxLines,
            validator: validator,
          ),
        ],
      ),
    );
  }
}

/// ---------------- STATE DROPDOWN ----------------
class _StateDropdown extends StatelessWidget {
  final List<String> states;
  final String? value;
  final bool loading;
  final ValueChanged<String?> onChanged;

  const _StateDropdown({
    required this.states,
    required this.value,
    required this.loading,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      hint: Text(loading ? 'Loading…' : 'State'),
      items: states
          .map((s) => DropdownMenuItem(value: s, child: Text(s)))
          .toList(),
      onChanged: loading ? null : onChanged,
      validator: (v) => v == null ? 'Required' : null,
    );
  }
}

