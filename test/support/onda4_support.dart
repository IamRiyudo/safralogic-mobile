import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/storage/json_store.dart';
import 'package:safralogic_mobile/core/sync/engine/local_data.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';

import 'fake_backend.dart';
import 'local_support.dart';

/// Pedido que chegou ao backend falso, com a consulta e o corpo.
class SpyRequest {
  SpyRequest(this.method, this.path, this.query, this.body);

  final String method;
  final String path;
  final Map<String, dynamic> query;
  final dynamic body;

  /// Campos do multipart, quando o corpo é um [FormData].
  FormData get form => body as FormData;
}

typedef SpyHandler = FakeReply Function(SpyRequest request);

/// Adaptador do Dio sem rede que guarda método, caminho, consulta e corpo.
/// Binário (PDF) sai por [bytesFor].
class SpyBackend implements HttpClientAdapter {
  SpyBackend(this.handler, {this.bytesFor});

  SpyHandler handler;
  Uint8List? Function(SpyRequest request)? bytesFor;
  final List<SpyRequest> requests = [];

  Iterable<SpyRequest> where(String method, String path) =>
      requests.where((r) => r.method == method && r.path == path);

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final request = SpyRequest(options.method, options.path, options.queryParameters, options.data);
    requests.add(request);
    final bytes = bytesFor?.call(request);
    if (bytes != null) {
      return ResponseBody.fromBytes(bytes, 200, headers: {
        Headers.contentTypeHeader: ['application/pdf'],
      });
    }
    final FakeReply reply;
    try {
      reply = handler(request);
    } on StateError {
      throw DioException(requestOptions: options, type: DioExceptionType.connectionError, error: 'sem rede');
    }
    return ResponseBody.fromString(
      reply.json == null ? '' : jsonEncode(reply.json),
      reply.status,
      headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio dioOn(SpyBackend backend) => Dio(BaseOptions(baseUrl: 'http://fake.test'))..httpClientAdapter = backend;

/// Erro do servidor no formato de `AdvancedErrorResponse` (`messages[0]`).
FakeReply serverError(int status, String message) => FakeReply(status, {'messages': [message]});

/// Sobe a [page] numa tela de celular com o tema do app.
Future<void> pumpPage(WidgetTester tester, Widget page, {double width = 390}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: Scaffold(body: SingleChildScrollView(child: page))));
  await tester.pump();
}

class _MemStore extends JsonStore {
  final data = <String, Object>{};
  @override
  Future<Object?> read(String name) async => data[name];
  @override
  Future<void> write(String name, Object value) async => data[name] = value;
  @override
  Future<void> delete(String name) async => data.remove(name);
}

class _Repo extends AgendaRepository {
  _Repo(this.snapshot) : super();
  final AgendaSnapshot snapshot;
  int syncs = 0;
  @override
  Future<AgendaSnapshot?> loadLocal() async => snapshot;
  @override
  Future<AgendaSnapshot> sync({bool Function()? isCurrent}) async {
    syncs++;
    return snapshot;
  }
}

/// Escopo do app com a agenda dada, para telas que leem o `AppScope`.
/// Devolve o repositório falso da agenda, para contar as atualizações.
Future<({AgendaController agenda, int Function() syncs})> pumpScoped(
  WidgetTester tester,
  Widget home,
  AgendaSnapshot snapshot, {
  double width = 390,
  double height = 844,
  LocalData? local,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final backend = FakeBackend((_) => FakeReply(200, {}));
  final service = buildAuthService(backend);
  final auth = AuthController(service);
  final api = ApiClient(auth: service, onSessionExpired: auth.sessionExpired);
  // A janela de plantio da ficha pede ao servidor: responde a rede falsa, sem relógio de conexão pendente.
  api.dio.httpClientAdapter = backend;
  final repo = _Repo(snapshot);
  final agenda = AgendaController(repo);
  await agenda.start();
  // Banco do aparelho em memória: as abas que leem dele (laudos) abrem vazias.
  final memory = TestLocal();
  addTearDown(memory.close);
  await tester.pumpWidget(
    AppScope(
      local: local ?? memory.data,
      auth: auth,
      api: api,
      agenda: agenda,
      settings: AppSettings(_MemStore()),
      child: MaterialApp(theme: AppTheme.light(), home: home),
    ),
  );
  await tester.pump();
  return (agenda: agenda, syncs: () => repo.syncs);
}
