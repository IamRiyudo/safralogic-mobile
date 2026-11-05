import 'package:flutter/material.dart';

import 'app.dart';
import 'app_scope.dart';
import 'core/api/api_client.dart';
import 'core/auth/auth_controller.dart';
import 'core/auth/auth_service.dart';
import 'core/sync/sync_queue.dart';
import 'features/agenda/agenda_controller.dart';
import 'features/agenda/agenda_repository.dart';
import 'features/settings/app_settings.dart';
import 'features/visit/visit_queue.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final authService = AuthService();
  final auth = AuthController(authService);
  final api = ApiClient(auth: authService, onSessionExpired: auth.sessionExpired);

  final agenda = AgendaController(AgendaRepository(dio: api.dio));

  final visits = VisitQueue(dio: api.dio, onSent: agenda.refresh);

  final syncQueue = SyncQueue(dio: api.dio, onSent: agenda.refresh);

  final settings = AppSettings();
  await settings.load();

  runApp(AppScope(
    auth: auth,
    api: api,
    agenda: agenda,
    visits: visits,
    syncQueue: syncQueue,
    settings: settings,
    child: const SafraLogicApp(),
  ));
  await auth.restore();
}
