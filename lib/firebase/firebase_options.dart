import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return android;
    }
    throw UnsupportedError(
      'DefaultFirebaseOptions have only been configured for Android.',
    );
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAzJ5PyIE4NjgCKzWTH6Az9i7b3s-GV8Zw',
    appId: '1:1048356042116:android:ab95b84f2ad6117c0099d1',
    messagingSenderId: '1048356042116',
    projectId: 'vkart-grocery',
    storageBucket: 'vkart-grocery.firebasestorage.app',
  );
}
