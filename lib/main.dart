import 'dart:async';

import 'package:flutter/material.dart';

import 'app.dart';
import 'app_scope.dart';
import 'features/alerts/alerts_controller.dart';
import 'features/alerts/alerts_repository.dart';
import 'core/api/api_client.dart';
import 'core/auth/auth_controller.dart';
import 'core/auth/auth_service.dart';
import 'core/db/account_database.dart';
import 'core/security/app_lock.dart';
import 'core/security/local_auth_authenticator.dart';
import 'core/storage/account_session.dart';
import 'core/storage/account_wiper.dart';
import 'core/storage/remote_wipe_handler.dart';
import 'core/storage/json_store.dart';
import 'core/sync/engine/changes_puller.dart';
import 'core/sync/engine/local_data.dart';
import 'core/sync/engine/sync_coordinator.dart';
import 'core/sync/engine/sync_engine.dart';
import 'core/sync/engine/json_migration.dart';
import 'core/sync/pending_sends.dart';
import 'features/agenda/agenda_controller.dart';
import 'features/agenda/agenda_repository.dart';
import 'features/settings/app_settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final authService = AuthService();
  // O app abre trancado; entrar com usuário e senha já é a identificação.
  final appLock = AppLock(authenticator: LocalAuthAuthenticator());
  final auth = AuthController(authService, onPasswordLogin: appLock.markUnlocked);
  // A API nasce antes do motor e do banco, que dependem dela: o apagador só
  // existe depois, e a limpeza remota o alcança por aqui.
  late final AccountWiper wiper;
  final remoteWipe = RemoteWipeHandler(auth: auth, wipeData: () => wiper.wipe());
  final api = ApiClient(
    auth: authService,
    onSessionExpired: auth.sessionExpired,
    onRemoteWipe: remoteWipe.handle,
  );

  final folder = AccountFolder();
  final store = JsonStore.ofAccount(folder);
  final database = AccountDatabase(folder: folder);

  // As filas antigas entram no banco uma vez por conta, antes da primeira rodada.
  final imported = Expando<bool>();
  final coordinator = SyncCoordinator(() async {
    final db = await database.current;
    if (imported[db] == null) {
      imported[db] = true;
      try {
        await JsonQueueMigration(db, store).run();
      } on Object catch (e) {
        imported[db] = null;
        debugPrint('Fila antiga não importada, tenta na próxima rodada: ${e.runtimeType}');
      }
    }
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

  final alerts = AlertsController(AlertsRepository(api.dio));

  final pending = PendingSends(database: () => database.current, coordinator: coordinator);

  AccountSession(
    changes: auth,
    accountId: () => auth.accountId,
    folder: folder,
    bound: [coordinator, agenda, pending, database, alerts],
  );

  wiper = AccountWiper(
    pending: pending,
    agenda: agenda,
    coordinator: coordinator,
    database: database,
    folder: folder,
  );

  final settings = AppSettings();
  await settings.load();

  runApp(AppScope(
    auth: auth,
    api: api,
    agenda: agenda,
    pending: pending,
    local: local,
    coordinator: coordinator,
    database: database,
    folder: folder,
    wiper: wiper,
    appLock: appLock,
    alerts: alerts,
    settings: settings,
    child: const SafraLogicApp(),
  ));
  await auth.restore();
}
