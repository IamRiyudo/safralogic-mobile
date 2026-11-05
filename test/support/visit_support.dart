import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/storage/json_store.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_coordinator.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_engine.dart';
import 'package:safralogic_mobile/core/sync/pending_sends.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';
import 'package:safralogic_mobile/features/visit/visit_repository.dart';

import 'fake_backend.dart';
import 'local_support.dart';

class FakeAuth extends Fake implements AuthController {}

class FakeApi extends Fake implements ApiClient {
  FakeApi(this.dio);
  @override
  final Dio dio;
}

class FakeSettings extends Fake implements AppSettings {}

/// Coordenador que diz que está sem sinal, como depois de uma rodada que falhou.
class OfflineCoordinator extends SyncCoordinator {
  OfflineCoordinator() : super(() => throw UnimplementedError());
  @override
  SyncActivity get activity => SyncActivity.offline;
}

/// Armazenamento em memória, para rascunhos em teste de tela (arquivo real exige
/// tempo de verdade, que o `testWidgets` não deixa passar).
class MemJsonStore extends JsonStore {
  final data = <String, Object>{};
  @override
  Future<Object?> read(String name) async => data[name];
  @override
  Future<void> write(String name, Object value) async =>
      data[name] = jsonDecode(jsonEncode(value)) as Object;
  @override
  Future<void> delete(String name) async => data.remove(name);
}

/// A pilha de visitas inteira, sobre um banco em memória: a fila, a agenda e o
/// repositório leem o mesmo banco. Nada sobe sozinho (como sem sinal); [upload] roda o
/// motor real contra o backend falso, quando o teste quer "o sinal voltou".
class VisitStack {
  VisitStack({FakeHandler? handler, SyncCoordinator? coordinator})
    : backend = FakeBackend(handler ?? (_) => FakeReply(404)) {
    dio = Dio(BaseOptions(baseUrl: 'http://teste'))
      ..httpClientAdapter = backend;
    local = TestLocal();
    pending = PendingSends(
      database: () async => local.db,
      coordinator: coordinator,
    );
    agenda = AgendaController(AgendaRepository(local: local.data));
  }

  final FakeBackend backend;
  late final Dio dio;
  late final TestLocal local;
  late final PendingSends pending;
  late final AgendaController agenda;
  final drafts = MemJsonStore();
  Directory? dir;
  bool _started = false;

  /// Pasta da conta em disco de verdade (só para teste que copia foto).
  Future<Directory> accountDir() async =>
      dir ??= await Directory.systemTemp.createTemp('conta_');

  /// Deixa o banco e os arquivos (tempo de verdade) terminarem, e a tela se redesenhar.
  /// Tela que inicia a agenda e a fila sozinha (a home) pede [rounds] maior: cada
  /// consulta começada dentro do teste só avança quando a tela é redesenhada.
  Future<void> settle(WidgetTester tester, {int rounds = 1}) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
  }

  Future<UploadOutcome> upload() => SyncEngine(db: local.db, dio: dio).upload();

  VisitRepository repository({DateTime Function()? clock}) =>
      VisitRepository(local.data, pending, () async => dir, clock: clock);

  /// Marca a primeira descida como feita: sem ela a agenda mostra o esqueleto.
  Future<void> markSynced() => local.db
      .into(local.db.syncCursors)
      .insert(
        SyncCursorsCompanion.insert(entity: 'reports'),
        mode: InsertMode.insertOrReplace,
      );

  /// Sobe a [home] com o escopo do app sobre esta pilha.
  /// Com [startServices] falso, a tela inicia a agenda e a fila (como a home faz): iniciar
  /// também aqui travaria o banco, que atende uma consulta por vez.
  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    double width = 390,
    double height = 844,
    SyncCoordinator? coordinator,
    AuthController? auth,
    AccountFolder? folder,
    bool startServices = true,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final first = !_started;
    _started = true;
    if (first) {
      addTearDown(() async {
        pending.closeAccount();
        agenda.closeAccount();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        pending.dispose();
        agenda.dispose();
        await local.close();
        if (dir != null && dir!.existsSync()) {
          await dir!.delete(recursive: true);
        }
      });
      await tester.runAsync(markSynced);
    }
    await tester.pumpWidget(
      AppScope(
        local: local.data,
        pending: pending,
        coordinator: coordinator,
        auth: auth ?? FakeAuth(),
        folder: folder,
        api: FakeApi(dio),
        agenda: agenda,
        settings: FakeSettings(),
        child: MaterialApp(theme: AppTheme.light(), home: home),
      ),
    );
    if (first && startServices) {
      await tester.runAsync(() async {
        await agenda.start();
        await pending.start();
        await Future<void>.delayed(const Duration(milliseconds: 30));
      });
    }
    await tester.pump();
  }
}
