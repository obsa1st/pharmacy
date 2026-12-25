// GENERATED TEMPLATE — Replace this file by running:
//   dart pub global activate flutterfire_cli
//   flutterfire configure
//
// Keeping this placeholder allows the project structure to be analyzed before
// connecting your own Firebase project.

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are only configured for Android. '
          'Run `flutterfire configure` to generate options for your Firebase project.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAVHizgALRxQ6vVwp10vbQwDEWdg3uBc3w',
    appId: '1:756204519819:android:5f60f048504fe3ba7eef8e',
    messagingSenderId: '756204519819',
    projectId: 'pharmacy-b5bfd',
    storageBucket: 'pharmacy-b5bfd.firebasestorage.app',
  );
}
