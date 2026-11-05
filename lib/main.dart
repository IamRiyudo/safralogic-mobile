import 'dart:async';

import 'package:flutter/material.dart';

import 'app.dart';
import 'app_scope.dart';
import 'core/api/api_client.dart';
import 'core/auth/auth_controller.dart';
import 'core/auth/auth_service.dart';
import 'core/db/account_database.dart';
import 'core/storage/account_session.dart';
import 'core/storage/json_store.dart';
import 'core/sync/engine/changes_puller.dart';
import 'core/sync/engine/local_data.dart';
import 'core/sync/engine/sync_coordinator.dart';
import 'core/sync/engine/sync_engine.dart';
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

  final folder = AccountFolder();
  final store = JsonStore.ofAccount(folder);
  final database = AccountDatabase(folder: folder);

  final coordinator = SyncCoordinator(() async {
    final db = await database.current;
    return SyncParts(
      db: db,
      engine: SyncEngine(db: db, dio: api.dio),
      puller: ChangesPuller(db: db, dio: api.dio),
    );
  });
  final local = LocalData(
    database: () => database.current,
    onWrite: () => unawaited(coordinator.sync()),
  );

  final agenda = AgendaController(
    AgendaRepository(local: local, coordinator: coordinator),
  );

  final visits = VisitQueue(dio: api.dio, store: store, onSent: agenda.refresh);

  final syncQueue = SyncQueue(dio: api.dio, store: store, onSent: agenda.refresh);

  AccountSession(
    changes: auth,
    accountId: () => auth.accountId,
    folder: folder,
    bound: [coordinator, agenda, visits, syncQueue, database],
  );

  final settings = AppSettings();
  await settings.load();

  runApp(AppScope(
    auth: auth,
    api: api,
    agenda: agenda,
    visits: visits,
    syncQueue: syncQueue,
    local: local,
    coordinator: coordinator,
    settings: settings,
    child: const SafraLogicApp(),
  ));
  await auth.restore();
}
