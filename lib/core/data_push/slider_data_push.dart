import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:sure_wholesaler/core/constants/collections.dart';
import 'package:sure_wholesaler/models/slider_model.dart'; 

class SliderDataPush {
  final FirebaseFirestore _firestore = FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'vkart-store');
  final FirebaseAuth _auth = FirebaseAuth.instance;


  List<SliderModel> _generateInitialData(String uid) {
    return [
      SliderModel(
        id: _firestore.collection(Collections.sliders).doc().id,
        title: 'Mega Electronics Sale',
        imageUrl:
            'https://images.pexels.com/photos/356056/pexels-photo-356056.jpeg?auto=compress&cs=tinysrgb&w=1200',
        category: ['Electronics'],
        clicks: 0,
        status: 'active',
        startDate: DateTime.now(),
        endDate: DateTime.now().add(const Duration(days: 30)),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),

      SliderModel(
        id: _firestore.collection(Collections.sliders).doc().id,
        title: 'New Fashion Collection',
        imageUrl:
            'https://images.pexels.com/photos/1884581/pexels-photo-1884581.jpeg?auto=compress&cs=tinysrgb&w=1200',
        category: ['Fashion'],
        clicks: 0,
        status: 'active',
        startDate: DateTime.now(),
        endDate: DateTime.now().add(const Duration(days: 30)),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),

      SliderModel(
        id: _firestore.collection(Collections.sliders).doc().id,
        title: 'Home & Living Deals',
        imageUrl:
            'https://images.pexels.com/photos/1571460/pexels-photo-1571460.jpeg?auto=compress&cs=tinysrgb&w=1200',
        category: ['Home'],
        clicks: 0,
        status: 'active',
        startDate: DateTime.now(),
        endDate: DateTime.now().add(const Duration(days: 30)),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),

      SliderModel(
        id: _firestore.collection(Collections.sliders).doc().id,
        title: 'Beauty Essentials',
        imageUrl:
            'https://images.pexels.com/photos/3373739/pexels-photo-3373739.jpeg?auto=compress&cs=tinysrgb&w=1200',
        category: ['Beauty'],
        clicks: 0,
        status: 'active',
        startDate: DateTime.now(),
        endDate: DateTime.now().add(const Duration(days: 30)),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),

      SliderModel(
        id: _firestore.collection(Collections.sliders).doc().id,
        title: 'Big Discount Offers',
        imageUrl:
            'https://images.pexels.com/photos/5632386/pexels-photo-5632386.jpeg?auto=compress&cs=tinysrgb&w=1200',
        category: ['Offers'],
        clicks: 0,
        status: 'active',
        startDate: DateTime.now(),
        endDate: DateTime.now().add(const Duration(days: 30)),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
      // Add more sliders as needed
    ];
  }

  /// Push slider data to Firestore
  Future<void> pushData() async {
    await clearData();
    debugPrint('Pushing slider data...');

    final batch = _firestore.batch();
    final sliders = _generateInitialData(_auth.currentUser?.uid ?? '');

    for (final slider in sliders) {
      batch.set(
        _firestore.collection(Collections.sliders).doc(slider.id),
        slider.toFirestore(),
      );
    }

    await batch.commit();
    debugPrint('Slider data pushed successfully');
  }

  /// Clear all slider data from Firestore
  Future<void> clearData() async {
    debugPrint('Clearing slider data...');

    final snapshot = await _firestore.collection(Collections.sliders).get();
    final batch = _firestore.batch();

    for (final doc in snapshot.docs) {
      batch.delete(doc.reference);
    }

    await batch.commit();
    debugPrint('Slider data cleared successfully');
  }
}
