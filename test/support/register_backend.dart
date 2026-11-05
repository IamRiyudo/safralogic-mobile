import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Pedido recebido, com os parâmetros de consulta (que o `FakeBackend`
/// genérico não guarda).
class RegisterRequest {
  RegisterRequest(this.method, this.path, this.query, this.body);

  final String method;
  final String path;
  final Map<String, dynamic> query;
  final dynamic body;

  @override
  String toString() => '$method $path $query $body';
}

typedef RegisterHandler = (int, Object?) Function(RegisterRequest r);

/// Backend falso para os cadastros: responde pelo handler e guarda os pedidos.
class RegisterBackend implements HttpClientAdapter {
  RegisterBackend(this.handler);

  RegisterHandler handler;
  final List<RegisterRequest> requests = [];

  Dio get dio => Dio(BaseOptions(baseUrl: 'http://fake/api/v1'))..httpClientAdapter = this;

  Iterable<RegisterRequest> where(String method, String path) =>
      requests.where((r) => r.method == method && r.path == path);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final r = RegisterRequest(options.method, options.path, options.queryParameters, options.data);
    requests.add(r);
    final (status, json) = handler(r);
    final reply = ResponseBody.fromString(
      json == null ? '' : jsonEncode(json),
      status,
      headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
    );
    if (status >= 400) {
      throw DioException.badResponse(
        statusCode: status,
        requestOptions: options,
        response: Response(
          requestOptions: options,
          statusCode: status,
          data: json,
        ),
      );
    }
    return reply;
  }

  @override
  void close({bool force = false}) {}
}

/// Corpo de página do Spring.
Map<String, Object?> page(List<Object?> content, {int total = -1, int number = 0, int size = 20}) {
  final totalElements = total < 0 ? content.length : total;
  final totalPages = (totalElements / size).ceil().clamp(1, 1 << 20);
  return {
    'content': content,
    'totalElements': totalElements,
    'number': number,
    'totalPages': totalPages,
    'last': number + 1 >= totalPages,
  };
}

Map<String, Object?> producerJson(int id, String name, {int farms = 0, String type = 'CPF'}) => {
      'id': id,
      'name': name,
      'email': '${name.split(' ').first.toLowerCase()}@mail.com',
      'whatsapp': null,
      'documentType': type,
      'farmCount': farms,
    };

Map<String, Object?> farmJson(
  int id,
  String name, {
  int producerId = 1,
  double? lat,
  double? lon,
  int fields = 0,
}) =>
    {
      'id': id,
      'name': name,
      'city': 'Rio Verde',
      'state': 'GO',
      'producerId': producerId,
      'fieldCount': fields,
      'latitude': lat,
      'longitude': lon,
    };
