import '../middleware/dio_logging_interceptor.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:memorialkeeper/firebase_options.dart';

class AppConfig {
  AppConfig._();
  static late final Dio dio;
  static FirebaseAuth get firebaseAuth => FirebaseAuth.instance;
  static FirebaseFirestore get firestore => FirebaseFirestore.instance;

  static String get baseUrl => _getBaseUrl();

  static Future<void> init() async {
    // Explicit options are required on Windows (no google-services.json there).
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    _configureFirestore();
    dio = Dio(
      BaseOptions(
        baseUrl: _getBaseUrl(),
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    dio.interceptors.add(DioLoggingInterceptor());
  }

  /// On Windows, Firestore's native SDK aborts the whole process when it
  /// can't open its on-disk (LevelDB) cache, e.g. a corrupt cache, or the
  /// Store (MSIX) build seeing a cache an unpackaged build left in
  /// %LOCALAPPDATA%\firestore. The app never reads that cache (its offline
  /// copy is the local database; remote reads use Source.server), so keep
  /// Firestore in memory there. Must run before any other Firestore call.
  static void _configureFirestore() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) return;
    FirebaseFirestore.instance.settings =
        const Settings(persistenceEnabled: false);
  }

  static String _getBaseUrl() {
    return dotenv.get('API_BASE_URL', fallback: 'https://api.example.com');
  }
}
