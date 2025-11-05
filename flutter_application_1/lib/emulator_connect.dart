// emulator_connect.dart
// Helper to connect Flutter Firebase packages to local emulators.
// Usage: call `connectEmulators();` after `await Firebase.initializeApp();`

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

/// Connects Firebase services to local emulators when running in debug mode
/// or when running on localhost web. Adjust host/ports if your emulator
/// prints different ports.
void connectEmulators() {
  // Only connect in debug (or when explicitly running locally)
  // Remove or change the condition if you want different behavior.
  if (!kDebugMode) return;

  try {
    // Realtime Database emulator
    FirebaseDatabase.instance.useDatabaseEmulator('localhost', 9000);

    // Auth emulator
    FirebaseAuth.instance.useAuthEmulator('localhost', 9099);

  // Functions emulator: only connect if the client has the cloud functions package
  // (the project currently doesn't declare a functions package), so skip here.
  // If you add `firebase_functions` (or `cloud_functions`) to pubspec.yaml,
  // uncomment the line below and add the appropriate import.
  // FirebaseFunctions.instance.useFunctionsEmulator('localhost', 5001);

    // Helpful log
    // ignore: avoid_print
    print('Connected Flutter Firebase SDK to local emulators (db/auth/functions)');
  } catch (e) {
    // ignore: avoid_print
    print('Failed to connect to emulators: $e');
  }
}
