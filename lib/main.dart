import 'package:flutter/material.dart';

import 'app.dart';
import 'app_scope.dart';
import 'core/api/api_client.dart';
import 'core/auth/auth_controller.dart';
import 'core/auth/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final authService = AuthService();
  final auth = AuthController(authService);
  final api = ApiClient(auth: authService, onSessionExpired: auth.sessionExpired);

  runApp(AppScope(auth: auth, api: api, child: const SafraLogicApp()));
  await auth.restore();
}
