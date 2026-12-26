import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';

/// `--dart-define=EMULADOR=10.0.2.2` conecta con Firebase Emulator Suite
/// (10.0.2.2 es el PC visto desde el emulador de Android).
const String _hostEmulador = String.fromEnvironment('EMULADOR');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  if (_hostEmulador.isNotEmpty) {
    FirebaseFirestore.instance.useFirestoreEmulator(_hostEmulador, 8080);
    await FirebaseAuth.instance.useAuthEmulator(_hostEmulador, 9099);
  }
  // REQ-062: persistencia offline (activa por defecto en Android; explícita).
  FirebaseFirestore.instance.settings =
      const Settings(persistenceEnabled: true);
  runApp(const ProviderScope(child: StopApp()));
}
