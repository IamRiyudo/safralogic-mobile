import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_service.dart';

import 'support/fake_backend.dart';

void main() {
  Future<({ApiClient api, AuthService auth, FakeBackend backend})> build(
    FakeHandler handler, {
    Future<void> Function()? onRemoteWipe,
    Future<void> Function()? onSessionExpired,
    bool expired = false,
  }) async {
    final backend = FakeBackend(handler);
    final storage = emptyStorage();
    await storage.save(
      accessToken: sampleAccessToken,
      refreshToken: 'r1',
      expiresAt: expired ? DateTime.now().subtract(const Duration(minutes: 1)) : null,
    );
    final auth = AuthService(
      storage: storage,
      dio: Dio(BaseOptions(baseUrl: 'http://teste/api'))
        ..httpClientAdapter = backend,
    );
    final api = ApiClient(
      auth: auth,
      onSessionExpired: onSessionExpired ?? () async {},
      onRemoteWipe: onRemoteWipe,
    );
    api.dio.httpClientAdapter = backend;
    return (api: api, auth: auth, backend: backend);
  }

  FakeReply refreshOk() => FakeReply(200, {
        'accessToken': sampleAccessToken,
        'refreshToken': 'r2',
        'expiresIn': 300,
      });

  test('repetição que falha depois do 401 devolve o erro e a API segue viva',
      () async {
    var agenda = 0;
    final ctx = await build((request) {
      if (request.path.contains('refresh-token')) return refreshOk();
      agenda++;
      return FakeReply(agenda == 1 ? 401 : 500);
    });

    final failed = ctx.api.dio.get<void>('/agenda');
    await expectLater(
      failed.timeout(const Duration(seconds: 2)),
      throwsA(isA<DioException>()),
    );

    ctx.backend.handler = (_) => FakeReply(200, {'ok': true});
    final next = await ctx.api.dio
        .get<Map<String, dynamic>>('/outra')
        .timeout(const Duration(seconds: 2));
    expect(next.statusCode, 200);
  });

  test('sem sessão não chama o servidor nem avisa sessão expirada', () async {
    final ctx = await build((_) => FakeReply(200));
    await ctx.auth.storage.clear();

    await expectLater(
      ctx.api.dio.get<void>('/agenda'),
      throwsA(predicate((e) => isNetworkError(e as Object))),
    );
    expect(ctx.backend.requests, isEmpty);
  });

  test('404 do servidor é "não existe"; rede fora e outros erros não são', () {
    final req = RequestOptions(path: '/x');
    DioException ex(int? status, DioExceptionType type) => DioException(
      requestOptions: req,
      type: type,
      response: status == null ? null : Response<void>(requestOptions: req, statusCode: status),
    );
    expect(isNotFoundError(ex(404, DioExceptionType.badResponse)), isTrue);
    expect(isNotFoundError(ex(500, DioExceptionType.badResponse)), isFalse);
    expect(isNotFoundError(ex(null, DioExceptionType.connectionError)), isFalse);
    expect(isNotFoundError(StateError('x')), isFalse);
  });

  final wipeReply = FakeReply(401, {'code': 'REMOTE_WIPE_REQUESTED'});

  test('limpeza remota na renovação por 401: chama a limpeza, não a sessão expirada', () async {
    var wipes = 0;
    var expired = 0;
    final ctx = await build(
      (request) => request.path.contains('refresh-token') ? wipeReply : FakeReply(401),
      onRemoteWipe: () async => wipes++,
      onSessionExpired: () async => expired++,
    );

    await expectLater(ctx.api.dio.get<void>('/agenda'), throwsA(isA<DioException>()));

    expect(wipes, 1);
    expect(expired, 0);
  });

  test('limpeza remota na renovação antes da chamada: chama a limpeza e não envia a chamada', () async {
    var wipes = 0;
    final ctx = await build(
      (request) => request.path.contains('refresh-token') ? wipeReply : FakeReply(200),
      onRemoteWipe: () async => wipes++,
      expired: true,
    );

    await expectLater(ctx.api.dio.get<void>('/agenda'), throwsA(isA<DioException>()));

    expect(wipes, 1);
    expect(ctx.backend.requests.where((r) => r.path == '/agenda'), isEmpty);
  });
}
