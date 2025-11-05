import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'emulator_connect.dart';

// Minimal example main.dart that initializes Firebase and connects to local
// emulators in debug mode. If your project already has a main.dart, copy the
// call to `connectEmulators();` into your existing initialization code after
// `Firebase.initializeApp()`.

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  // Connect to emulators (this function is guarded by kDebugMode)
  connectEmulators();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Emulator Demo',
      home: Scaffold(
        appBar: AppBar(
          title: const Text('Flutter Emulator Demo'),
        ),
        body: const Center(
          child: Text('Firebase initialized and emulator connection attempted.'),
        ),
      ),
    );
  }
}
