import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return ios;
    }
    return android;
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCVT33OGqaS743w8Wi0xtwaDH0-SMMk7bI',
    appId: '1:513442686564:web:4e80a61d4797ea28fb2171',
    messagingSenderId: '513442686564',
    projectId: 'aysopp-8cf6b',
    authDomain: 'aysopp-8cf6b.firebaseapp.com',
    storageBucket: 'aysopp-8cf6b.firebasestorage.app',
    measurementId: 'G-CH0DRHYXKB',
    databaseURL:
        'https://aysopp-8cf6b-default-rtdb.europe-west1.firebasedatabase.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDP5Zvb1sfWqAiacVdtpaRBMSN-1-Onjzc',
    appId: '1:513442686564:android:d9f1f84c26bae107fb2171',
    messagingSenderId: '513442686564',
    projectId: 'aysopp-8cf6b',
    storageBucket: 'aysopp-8cf6b.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyAYBt5M0aEG1GAbq29NV4jMX71cqBbn7g8',
    appId: '1:513442686564:ios:26764b22cf784b53fb2171',
    messagingSenderId: '513442686564',
    projectId: 'aysopp-8cf6b',
    storageBucket: 'aysopp-8cf6b.firebasestorage.app',
    databaseURL:
        'https://aysopp-8cf6b-default-rtdb.europe-west1.firebasedatabase.app',
    iosBundleId: 'com.aysopp',
  );
}
