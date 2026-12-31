import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'src/core/app_controller.dart';
import 'src/core/server_store.dart';
import 'src/core/session_store.dart';
import 'src/core/theme_store.dart';
import 'src/ui/app_root.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final controller = AppController(
    serverStore: SharedPrefsServerStore(prefs),
    sessionStore: SecureSessionStore(storage: const FlutterSecureStorage()),
    themeStore: SharedPrefsThemeStore(prefs),
  );
  runApp(KoreAppRoot(controller: controller));
}
