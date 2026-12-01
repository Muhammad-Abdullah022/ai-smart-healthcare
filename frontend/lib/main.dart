import 'package:flutter/material.dart';

import 'app.dart';
import 'core/config/app_config.dart';
import 'core/i18n/lang.dart';
import 'core/theme/theme_controller.dart';
import 'providers/auth_provider.dart';
import 'services/api_client.dart';
import 'services/app_lock.dart';
import 'services/auth_repository.dart';
import 'services/token_storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await _start();
  } catch (e, st) {
    debugPrint('$e\n$st');
    runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: SingleChildScrollView(
              child: Text('The app could not start. Please send this to the developer:\n\n$e',
                  style: const TextStyle(fontSize: 15)),
            ),
          ),
        ),
      ),
    ));
  }
}

Future<void> _start() async {
  await AppConfig.load(); // server address chosen in the app, if any
  await AppLock.instance.load(); // fingerprint / face lock, if turned on
  await ThemeController.instance.load(); // light / dark
  await Lang.instance.load(); // English / Urdu

  // Build the app's services once and share them.
  final api = ApiClient(tokens: SecureTokenStorage());
  final auth = AuthProvider(AuthRepository(api));
  // Wake the online server early (free hosting sleeps when idle) while the splash screen shows.
  api.ping(AppConfig.apiBaseUrl);

  runApp(HealthcareApp(auth: auth));
}
