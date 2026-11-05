import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:safralogic_mobile/core/auth/auth_service.dart';
import 'package:safralogic_mobile/core/auth/token_storage.dart';

/// Pedido que chegou ao backend falso.
class RecordedRequest {
  RecordedRequest(
    this.method,
    this.path,
    this.body, [
    this.query = const {},
    this.headers = const {},
    this.receiveTimeout,
  ]);

  final String method;
  final String path;
  final dynamic body;
  final Map<String, dynamic> query;
  final Map<String, dynamic> headers;
  final Duration? receiveTimeout;
}

/// Resposta pronta do backend falso.
class FakeReply {
  FakeReply(this.status, [this.json]);

  final int status;
  final Object? json;
}

typedef FakeHandler = FakeReply Function(RecordedRequest request);

/// Adaptador do Dio que responde sem rede e guarda os pedidos recebidos.
/// Se o handler lançar [DioException], vale como falha de conexão.
class FakeBackend implements HttpClientAdapter {
  FakeBackend(this.handler);

  FakeHandler handler;
  final List<RecordedRequest> requests = [];

  RecordedRequest get last => requests.last;

  /// Backend que não consegue ser alcançado (modo avião).
  static FakeBackend offline() => FakeBackend((_) => throw StateError('offline'));

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final request = RecordedRequest(
      options.method,
      options.path,
      options.data,
      options.queryParameters,
      options.headers,
      options.receiveTimeout,
    );
    requests.add(request);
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
    return ResponseBody.fromString(body, reply.status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Access token de exemplo (assinatura falsa) de "Maria Souza".
const sampleAccessToken =
    'eyJhbGciOiJub25lIn0.'
    'eyJzdWIiOiJ1LTEiLCJuYW1lIjoiTWFyaWEgU291emEiLCJlbWFpbCI6Im1hcmlhQGV4ZW1wbG8uY29tIiwicmVhbG1fYWNjZXNzIjp7InJvbGVzIjpbIkFHUk9OT01PIl19fQ.'
    'x';

/// Corpo de um login bem-sucedido.
Map<String, Object?> loginOk() => {
      'accessToken': sampleAccessToken,
      'refreshToken': 'refresh-1',
      'expiresIn': 300,
    };

/// Serviço de autenticação ligado ao backend falso e a um cofre vazio.
AuthService buildAuthService(FakeBackend backend) {
  FlutterSecureStorage.setMockInitialValues({});
  final dio = Dio(BaseOptions(baseUrl: 'http://fake.test'))
    ..httpClientAdapter = backend;
  return AuthService(storage: TokenStorage(), dio: dio);
}

/// Cofre de tokens vazio, em memória.
TokenStorage emptyStorage() {
  FlutterSecureStorage.setMockInitialValues({});
  return TokenStorage();
}
