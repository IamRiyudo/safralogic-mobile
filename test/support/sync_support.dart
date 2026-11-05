import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/storage/json_store.dart';
import 'package:safralogic_mobile/core/sync/sync_queue.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';
import 'package:safralogic_mobile/features/visit/visit_queue.dart';

import 'fake_backend.dart';

/// Armazenamento em memória (sem plugin), para as telas que gravam na fila.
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

/// Servidor de mentira: cada chamada tira a próxima resposta do roteiro.
class ScriptedAdapter implements HttpClientAdapter {
  final List<Object> script = [];
  final List<RequestOptions> calls = [];

  void reply(int status, [Object? body]) =>
      script.add((status, body ?? <String, dynamic>{}));
  void dropConnection() => script.add('drop');

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    calls.add(options);
    final next = script.removeAt(0);
    if (next == 'drop') {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    final (status, data) = next as (int, Object);
    return ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Repo extends AgendaRepository {
  _Repo(this.snapshot) : super(dio: Dio());
  final AgendaSnapshot snapshot;
  @override
  Future<AgendaSnapshot?> loadLocal() async => snapshot;
  @override
  Future<AgendaSnapshot> sync({bool Function()? isCurrent}) async => snapshot;
}

/// Sobe [home] num AppScope com a [queue] dada (e o resto de mentira).
Future<AgendaController> pumpWithSyncQueue(
  WidgetTester tester,
  Widget home,
  SyncQueue queue,
  AgendaSnapshot snapshot, {
  VisitQueue? visits,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final service = buildAuthService(FakeBackend((_) => FakeReply(200, {})));
  final auth = AuthController(service);
  final api = ApiClient(auth: service, onSessionExpired: auth.sessionExpired);
  final agenda = AgendaController(_Repo(snapshot));
  await agenda.start();
  await tester.pumpWidget(
    AppScope(
      auth: auth,
      api: api,
      agenda: agenda,
      visits: visits ?? VisitQueue(dio: Dio(), store: MemJsonStore()),
      syncQueue: queue,
      settings: AppSettings(MemJsonStore()),
      child: MaterialApp(theme: AppTheme.light(), home: home),
    ),
  );
  await tester.pump();
  return agenda;
}
