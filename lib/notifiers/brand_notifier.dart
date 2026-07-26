import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:sure_wholesaler/models/brand_model.dart';
import 'package:sure_wholesaler/repositories/brand_repository.dart';

// extract providers
final brandRepositoryProvider = Provider<BrandRepository>((ref) {
  return BrandRepositoryImpl();
});

final brandsProvider =
    StateNotifierProvider<BrandNotifier, AsyncValue<List<BrandModel>>>((ref) {
  return BrandNotifier(ref.read(brandRepositoryProvider));
});

class BrandNotifier extends StateNotifier<AsyncValue<List<BrandModel>>> {
  final BrandRepository _repository;
  StreamSubscription<List<BrandModel>>? _subscription;
  BrandNotifier(this._repository) : super(const AsyncValue.loading()) {
    _init();
  }

  void _init() {
    _subscription = _repository.watchBrands().listen(
      (brands) {
        state = AsyncValue.data(brands);
      },
      onError: (error, stackTrace) {
        state = AsyncValue.error(error, stackTrace);
      },
    );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
