import 'package:dio/dio.dart';

/// Regras de erro de envio compartilhadas pelas filas do aparelho
/// (`VisitQueue` e `SyncQueue`).

/// Recusa que repetir não resolve (400, 403, 404, 409, 413, 415, 422...).
/// 401 (sessão), 408 e 429 (tente depois) e 5xx continuam sendo repetidos.
bool isPermanentRejection(int? status) =>
    status != null &&
    status >= 400 &&
    status < 500 &&
    status != 401 &&
    status != 408 &&
    status != 429;

/// Motivo escrito pelo servidor (`messages`, `message`, `detail`, `error`); sem
/// ele, uma frase com o código HTTP.
String serverMessage(DioException e) {
  final data = e.response?.data;
  if (data is Map) {
    final messages = data['messages'];
    final first = messages is List && messages.isNotEmpty ? messages.first : null;
    final msg = first ?? data['message'] ?? data['detail'] ?? data['error'];
    if (msg != null) return '$msg';
  }
  return 'O servidor recusou o envio (erro ${e.response?.statusCode ?? '-'}).';
}
