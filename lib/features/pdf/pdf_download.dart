import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Baixa um arquivo da API como bytes. A rota pede o token (`Authorization:
/// Bearer`), que o `ApiClient` põe sozinho; por isso nada de abrir por link.
///
/// Com `ResponseType.bytes`, o corpo de um erro também chega em bytes. Aqui ele
/// é lido como JSON, para a tela mostrar a `messages[0]` do servidor em vez de
/// um texto genérico.
Future<Uint8List> downloadBytes(Dio dio, String path) async {
  try {
    final response = await dio.get<List<int>>(
      path,
      options: Options(responseType: ResponseType.bytes, receiveTimeout: const Duration(minutes: 2)),
    );
    return Uint8List.fromList(response.data ?? const []);
  } on DioException catch (e) {
    final body = e.response?.data;
    if (body is List<int> && body.isNotEmpty) {
      try {
        final decoded = jsonDecode(utf8.decode(body));
        throw DioException(
          requestOptions: e.requestOptions,
          response: Response<dynamic>(
            requestOptions: e.requestOptions,
            statusCode: e.response?.statusCode,
            data: decoded,
          ),
          type: e.type,
          error: e.error,
        );
      } on FormatException {
        // Corpo que não é JSON: segue com o erro original.
      }
    }
    rethrow;
  }
}
