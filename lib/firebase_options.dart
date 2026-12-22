import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not configured for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAdiOnBdxZL3vhqnddNeQ7YjXI4JPZkdmY',
    appId: '1:1033201171875:android:353308daab03bfd352ae16',
    messagingSenderId: '1033201171875',
    projectId: 'lifemanager-c4aa2', // Your Project ID from the Firebase console
    storageBucket: 'lifemanager-c4aa2.firebasestorage.app',
  );
}