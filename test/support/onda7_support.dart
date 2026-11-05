import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';
import 'package:safralogic_mobile/features/visit/visit_queue.dart';

import 'fake_backend.dart';

/// Pedido com a consulta (`?page=0&size=20`), que o [FakeBackend] não guarda.
class QueryRequest {
  QueryRequest(this.method, this.path, this.query, this.body);

  final String method;
  final String path;
  final Map<String, dynamic> query;
  final dynamic body;
}

typedef QueryHandler = FakeReply Function(QueryRequest request);

/// Adaptador do Dio que guarda a consulta e aceita uma [gate]: enquanto ela
/// não completa, o pedido fica pendurado, como a geração de 5 minutos.
/// Cancelar o pedido (CancelToken) o interrompe.
class QueryBackend implements HttpClientAdapter {
  QueryBackend(this.handler);

  QueryHandler handler;
  final List<QueryRequest> requests = [];
  Completer<void>? gate;

  QueryRequest get last => requests.last;

  Iterable<QueryRequest> where(String method, String path) =>
      requests.where((r) => r.method == method && r.path == path);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final request = QueryRequest(options.method, options.path, options.queryParameters, options.data);
    requests.add(request);
    final pending = gate;
    if (pending != null) {
      final cancelled = Completer<void>();
      unawaited(cancelFuture?.then((_) {
        if (!cancelled.isCompleted) cancelled.complete();
      }));
      await Future.any([pending.future, cancelled.future]);
      if (cancelled.isCompleted) {
        throw DioException.requestCancelled(requestOptions: options, reason: 'cancelado');
      }
    }
    final FakeReply reply;
    try {
      reply = handler(request);
    } on StateError {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: 'sem rede',
      );
    }
    final body = reply.json == null ? '' : jsonEncode(reply.json);
    final response = ResponseBody.fromString(body, reply.status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
    return response;
  }

  @override
  void close({bool force = false}) {}
}

Dio dioFor(HttpClientAdapter backend) =>
    Dio(BaseOptions(baseUrl: 'http://fake.test'))..httpClientAdapter = backend;

class FakeAgendaRepo extends AgendaRepository {
  FakeAgendaRepo(this.snapshot) : super(dio: Dio());

  final AgendaSnapshot? snapshot;
  int syncs = 0;

  @override
  Future<AgendaSnapshot?> loadLocal() async => snapshot;

  @override
  Future<AgendaSnapshot> sync({bool Function()? isCurrent}) async {
    syncs++;
    return snapshot!;
  }

  @override
  Future<void> clearLocal() async {}
}

/// Retrato de exemplo: duas fazendas (uma com nome de pior caso) e três talhões.
AgendaSnapshot sampleSnapshot({List<LibraryItem> library = const []}) => AgendaSnapshot(
      syncedAt: DateTime(2026, 11, 5, 8),
      farms: const [
        Farm(id: 1, name: 'Fazenda Boa Vista', city: 'Rio Verde', state: 'GO'),
        Farm(
          id: 2,
          name: 'Fazenda Santa Maria do Rio Preto Grande do Sul Agropecuária e Participações',
          city: 'Sorriso',
          state: 'MT',
        ),
      ],
      fields: const [
        Field(id: 3, farmId: 1, identification: 'Talhão 1'),
        Field(id: 4, farmId: 1, identification: 'Talhão 2'),
        Field(
          id: 5,
          farmId: 2,
          identification:
              'Talhão da Várzea Baixa junto ao Córrego Água Fria, lado esquerdo da estrada principal',
        ),
      ],
      operations: const [],
      visits: const [],
      library: library,
    );

class ScopeHandles {
  ScopeHandles(this.agenda, this.repo);

  final AgendaController agenda;
  final FakeAgendaRepo repo;

  int get agendaSyncs => repo.syncs;
}

/// Monta [page] dentro do `AppScope` com a agenda de exemplo, sem rede.
Future<ScopeHandles> pumpInScope(
  WidgetTester tester,
  Widget page, {
  double width = 390,
  AgendaSnapshot? snapshot,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final backend = FakeBackend((_) => FakeReply(200, {}));
  final service = buildAuthService(backend);
  final auth = AuthController(service);
  final api = ApiClient(auth: service, onSessionExpired: auth.sessionExpired);
  final repo = FakeAgendaRepo(snapshot ?? sampleSnapshot());
  final agenda = AgendaController(repo);
  final visits = VisitQueue(dio: Dio());
  addTearDown(visits.dispose);
  await agenda.start();

  await tester.pumpWidget(
    AppScope(
      auth: auth,
      api: api,
      agenda: agenda,
      visits: visits,
      settings: AppSettings(),
      child: MaterialApp(theme: AppTheme.light(), home: page),
    ),
  );
  await tester.pump();
  return ScopeHandles(agenda, repo);
}
