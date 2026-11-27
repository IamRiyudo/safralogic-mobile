import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/auth/auth_service.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';

import 'fake_backend.dart';

/// Pedido que chegou ao backend falso do assistente.
class StreamRequest {
  StreamRequest(this.options);

  final RequestOptions options;

  Map<String, dynamic> get body => options.data as Map<String, dynamic>;
}

/// Backend falso que responde `POST /ai/stream` com um corpo em pedaços que o
/// teste controla. Nada sai do processo: não há rede nem IA de verdade.
class FakeStreamBackend implements HttpClientAdapter {
  FakeStreamBackend();

  final List<StreamRequest> requests = [];
  int status = 200;

  /// Se não nulo, a chamada falha como falha de conexão (modo avião).
  DioExceptionType? failWith;

  /// Pedidos `POST /ai/actions/{id}/{confirm|cancel|undo}` que chegaram.
  final List<RequestOptions> actionRequests = [];

  /// Respostas dos próximos pedidos de ação, na ordem; cada uma é o status e o
  /// corpo JSON. Sem nenhuma na fila, a ação falha como falha de conexão.
  final List<(int, Map<String, Object?>)> actionReplies = [];

  /// Se não nulo, o pedido de ação fica parado até o teste completar.
  Completer<void>? actionGate;
  StreamController<Uint8List>? _body;

  bool get hasOpenStream => _body != null && !_body!.isClosed;

  /// Entrega um pedaço de bytes, como chegaria da rede.
  void sendBytes(List<int> bytes) => _body!.add(Uint8List.fromList(bytes));

  void sendText(String text) => sendBytes(utf8.encode(text));

  /// Entrega uma linha `data:` com o JSON dado.
  void sendEvent(Map<String, Object?> json) =>
      sendText('data:${jsonEncode(json)}\n\n');

  Future<void> finish() => _body!.close();

  void failStream(Object error) => _body!.addError(error);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path.startsWith('/ai/actions/')) {
      return _answerAction(options);
    }
    requests.add(StreamRequest(options));
    final failure = failWith;
    if (failure != null) {
      throw DioException(
        requestOptions: options,
        type: failure,
        error: 'falha simulada',
      );
    }
    final body = _body = StreamController<Uint8List>();
    // Cancelar o pedido fecha o corpo com erro, como o adaptador de verdade.
    unawaited(
      cancelFuture?.then((_) {
        if (!body.isClosed) {
          body.addError(
            DioException.requestCancelled(
              requestOptions: options,
              reason: 'cancelado',
            ),
          );
          body.close();
        }
      }),
    );
    return ResponseBody(
      body.stream,
      status,
      headers: {
        Headers.contentTypeHeader: ['text/event-stream'],
      },
    );
  }

  Future<ResponseBody> _answerAction(RequestOptions options) async {
    actionRequests.add(options);
    await actionGate?.future;
    if (actionReplies.isEmpty) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: 'sem sinal',
      );
    }
    final (status, json) = actionReplies.removeAt(0);
    return ResponseBody.fromString(
      jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Cliente da API ligado ao backend falso, com sessão aberta.
Future<ApiClient> buildFakeApi(FakeStreamBackend backend) async {
  final storage = emptyStorage();
  await storage.save(accessToken: sampleAccessToken, refreshToken: 'r1');
  final auth = AuthService(
    storage: storage,
    dio: Dio(BaseOptions(baseUrl: 'http://teste/api'))
      ..httpClientAdapter = FakeBackend((_) => FakeReply(200)),
  );
  final api = ApiClient(auth: auth, onSessionExpired: () async {});
  api.dio.httpClientAdapter = backend;
  return api;
}

/// Monta [page] dentro do AppScope com o backend falso de streaming.
Future<void> pumpWithStreamBackend(
  WidgetTester tester,
  Widget page,
  FakeStreamBackend backend, {
  double width = 390,
  bool disableAnimations = false,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final authService = AuthService(
    storage: emptyStorage(),
    dio: Dio(BaseOptions(baseUrl: 'http://teste/api'))
      ..httpClientAdapter = FakeBackend((_) => FakeReply(200)),
  );
  // O cofre de tokens falso é compartilhado: o cliente da API vem por último
  // para a sessão que ele grava não ser apagada.
  final api = await buildFakeApi(backend);
  final auth = AuthController(authService);

  await tester.pumpWidget(
    AppScope(
      auth: auth,
      api: api,
      agenda: AgendaController(AgendaRepository()),
      settings: AppSettings(),
      child: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 844),
          disableAnimations: disableAnimations,
        ),
        child: MaterialApp(home: Scaffold(body: page)),
      ),
    ),
  );
  await tester.pump();
}
