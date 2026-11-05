import 'package:dio/dio.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';

/// Texto de erro para a tela: sem sinal é dito como tal; erro do servidor usa a
/// mensagem que ele mandou (`messages`, `message`, `detail`); o resto cai no
/// [fallback]. Nunca mostra o texto cru da exceção.
String errorText(Object error, String fallback) {
  if (isNetworkError(error)) {
    return 'Sem sinal com o servidor. Confira a conexão e tente de novo.';
  }
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map) {
      final messages = data['messages'];
      final first = messages is List && messages.isNotEmpty ? messages.first : null;
      final msg = first ?? data['message'] ?? data['detail'];
      if (msg is String && msg.isNotEmpty) return localizeDates(msg);
    }
  }
  return fallback;
}
