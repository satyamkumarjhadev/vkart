// firebase_options.dart
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform; 

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBgoUCHPiaLyyzpiez8FpRTrGEo__zXQXM',
    appId: '1:1082811529012:web:adf883506704b45d719761',
    messagingSenderId: '1082811529012',
    projectId: 'eco-grocery-app-3e56e',
    authDomain: 'eco-grocery-app-3e56e.firebaseapp.com',
    storageBucket: 'eco-grocery-app-3e56e.firebasestorage.app',
    measurementId: 'G-730V6BKLZX',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyArK4u07KkUQfNCuigoUKZ3Yl-TNSBivC8',
    appId: '1:1082811529012:android:c0160cc81b7ec783719761',
    messagingSenderId: '1082811529012',
    projectId: 'eco-grocery-app-3e56e',
    storageBucket: 'eco-grocery-app-3e56e.firebasestorage.app',
  );
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyAAuDEIzuTDsnDui_bD46-YIMJ3Bnn3ieI',
    appId: '1:1082811529012:ios:21a6e9e1ad537e97719761',
    messagingSenderId: '1082811529012',
    projectId: 'eco-grocery-app-3e56e',
    storageBucket: 'eco-grocery-app-3e56e.firebasestorage.app',
    iosBundleId: 'com.example.sureWholesaler',
  );
  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyAAuDEIzuTDsnDui_bD46-YIMJ3Bnn3ieI',
    appId: '1:1082811529012:ios:21a6e9e1ad537e97719761',
    messagingSenderId: '1082811529012',
    projectId: 'eco-grocery-app-3e56e',
    storageBucket: 'eco-grocery-app-3e56e.firebasestorage.app',
    iosBundleId: 'com.example.sureWholesaler',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyBgoUCHPiaLyyzpiez8FpRTrGEo__zXQXM',
    appId: '1:1082811529012:web:7fbe63b75c5150f5719761',
    messagingSenderId: '1082811529012',
    projectId: 'eco-grocery-app-3e56e',
    authDomain: 'eco-grocery-app-3e56e.firebaseapp.com',
    storageBucket: 'eco-grocery-app-3e56e.firebasestorage.app',
    measurementId: 'G-07KG93SJ0Y',
  );
}
